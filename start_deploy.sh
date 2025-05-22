#!/bin/bash

CUSTOM_DB_PASSWORD=""
AUTO_GEN=true

usage() {
  cat <<EOF
  Usage: $0 [-p PASSWORD] [-h]

    -p, --password   Specify your own DB password (instead of random)
    -h, --help       Show this help message
EOF
exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -p|--password)
      if [[ -n "${2-}" ]]; then
        CUSTOM_DB_PASSWORD="$2"
        AUTO_GEN=false
        shift 2
      else
        echo "Error: --password requires an argument."
        usage
      fi
      ;;
    -h|--help)
      usage
      ;;
    *)
      echo "Unknown option: $1"
      usage
      ;;
  esac
done
### START_DEPLOYMENT SCRIPT
# First source the extra files, such as config.sh, for extra methods + configured variables
source ./config.sh
source ./gcloud.sh
source ./helpers.sh
source ./teamname.sh

set -o allexport
source ./.env
set +o allexport

# Enable necessary APIs in the selected Google Cloud project
enable_apis() {
    echo "Enabling necessary APIs in Google Cloud project..."
    gcloud services enable sqladmin.googleapis.com \
    servicenetworking.googleapis.com \
    cloudbilling.googleapis.com \
    compute.googleapis.com \
    aiplatform.googleapis.com \
	  dns.googleapis.com \
	  cloudresourcemanager.googleapis.com \
	  storage-api.googleapis.com \
    storage-component.googleapis.com \
	  iam.googleapis.com \
	  redis.googleapis.com \
	  secretmanager.googleapis.com \
    certificatemanager.googleapis.com \
    --quiet
}

# Checks if curl + jq are installed on the system
check_prerequisites() {
  echo "Checking curl and jq installation..."
  if ! command -v curl &>/dev/null; then
    echo "Curl not installed, installing now. Enter your password if you are prompted to do so."
    sudo apt-get install curl jq
  fi
}

create_project() {
  echo "Creating project $PROJECT_ID"
  if ! gcloud projects describe "$PROJECT_ID" &>/dev/null; then
    gcloud projects create "$PROJECT_ID" \
      --name="$PROJECT_NAME" \
      ${ORGANIZATION_ID:+--organization="$ORGANIZATION_ID"} \
      ${FOLDER_ID:+--folder="$FOLDER_ID"}
  else
    echo "Project $PROJECT_ID already exists, skipping creation."
  fi

  echo "➡️  Setting active project to $PROJECT_ID"
  gcloud config set project "$PROJECT_ID" --quiet
}

link_billing() {
  echo "Linking billing account to $PROJECT_ID "
  gcloud billing projects link "$PROJECT_ID" \
    --billing-account="$BILLING_ACCOUNT_ID" \
    --quiet
}

setup_private_ip_peering() {
    echo "Checking for existing VPC peering to $SERVICE on network $NETWORK…"
    # list only the peering name(s) for this network
    existing_peering=$(gcloud services vpc-peerings list \
      --network="$NETWORK" \
      --format="value(peering)" 2>/dev/null || true)

    if echo "$existing_peering" | grep -q "^servicenetworking-googleapis-com\$"; then
      echo "Peering already exists (servicenetworking-googleapis-com)."
      echo "Ensuring reserved range $RANGE_NAME exists…"
      if ! gcloud compute addresses describe "$RANGE_NAME" --global &>/dev/null; then
        gcloud compute addresses create "$RANGE_NAME" \
          --global \
          --purpose=VPC_PEERING \
          --addresses="${CIDR%%/*}" \
          --prefix-length="${CIDR##*/}" \
          --network="$NETWORK"
      fi

      echo "Updating peering to add range $RANGE_NAME…"
      gcloud services vpc-peerings update \
        --service="$SERVICE" \
        --network="$NETWORK" \
        --ranges="$RANGE_NAME" \
        --force

    else
      echo "No existing peering found."
      echo "Creating reserved range $CIDR as $RANGE_NAME…"
      gcloud compute addresses create "$RANGE_NAME" \
        --global \
        --purpose=VPC_PEERING \
        --addresses="${CIDR%%/*}" \
        --prefix-length="${CIDR##*/}" \
        --network="$NETWORK"

      echo "Connecting $SERVICE to $NETWORK using range $RANGE_NAME…"
      gcloud services vpc-peerings connect \
        --service="$SERVICE" \
        --network="$NETWORK" \
        --ranges="$RANGE_NAME"
    fi

    echo "⟶ Final peering status:"
    gcloud services vpc-peerings list --network="$NETWORK"
}

create_env_secret() {
  if gcloud secrets describe $DOTENV_SECRET_NAME --project="$PROJECT_ID" &>/dev/null; then
    echo "Adding new version to $DOTENV_SECRET_NAME…"
    gcloud secrets versions add dotenv \
      --data-file=.env \
      --project="$PROJECT_ID" \
      --quiet
  else
    echo "Creating dotenv secret…"
    gcloud secrets create $DOTENV_SECRET_NAME \
      --data-file=.env \
      --replication-policy="automatic" \
      --project="$PROJECT_ID" \
      --quiet
  fi
}

create_redis_datastore() {
  echo "Creating Redis instance $REDIS_INSTANCE_NAME..."
  gcloud redis instances create $REDIS_INSTANCE_NAME \
  --tier=$REDIS_TIER \
  --size=$REDIS_SIZE \
  --region=$REGION \
  --redis-version=$REDIS_VERSION \
  --network=default \
  --connect-mode=PRIVATE_SERVICE_ACCESS \
  --display-name="$REDIS_INSTANCE_NAME" \
  --enable-auth \
  --quiet || echo "Skipping"
}

extract_redis_info() {
  echo -n "Waiting for Redis to be ready"
  until gcloud redis instances describe $REDIS_INSTANCE_NAME \
    --region=$REGION \
    --format="get(state)" \
    | grep -q READY; do
    echo -n .
    sleep 5
  done
  echo "Redis is Ready!"

  REDIS_HOST=$(gcloud redis instances describe $REDIS_INSTANCE_NAME \
    --region=$REGION \
    --format="get(host)")
  REDIS_PORT=$(gcloud redis instances describe $REDIS_INSTANCE_NAME \
    --region=$REGION \
    --format="get(port)")

  REDIS_AUTH=$(gcloud redis instances get-auth-string $REDIS_INSTANCE_NAME \
    --region=$REGION \
    --format="value(authString)")
  
  echo "Redis available at $REDIS_HOST:$REDIS_PORT"
}

store_redis_secret() {
  if ! gcloud secrets describe $REDIS_AUTH_SECRET &>/dev/null; then
    echo -n "$REDIS_AUTH" | \
      gcloud secrets create $REDIS_AUTH_SECRET \
        --data-file=- \
        --replication-policy="automatic"
    echo "Created Secret Manager secret $REDIS_AUTH_SECRET"
  else
    echo "Secret Manager already has $REDIS_AUTH_SECRET, skipping"
  fi
}

get_current_caller() {
  acct=$(gcloud auth list \
    --filter="status:ACTIVE" \
    --format="value(account)")
  if [[ "$acct" == *.gserviceaccount.com ]]; then
    echo "serviceAccount:${acct}"
  else
    echo "user:${acct}"
  fi
}

create_bucket_service_account() {
  echo "Creating Cloud Bucket service account..."
  if ! gcloud iam service-accounts describe "$SERVICE_ACCOUNT_EMAIL" \
     --project="$PROJECT_ID" &>/dev/null; then

  echo "Creating service account $SERVICE_ACCOUNT_EMAIL…"
  gcloud iam service-accounts create "$SERVICE_ACCOUNT_NAME" \
    --display-name="Bucket Service Account" \
    --project="$PROJECT_ID" \
    --quiet
  else
  echo "Service account $SERVICE_ACCOUNT_EMAIL already exists."
  fi

  CALLER="$(get_current_caller)"
  echo "Granting $CALLER the serviceAccountUser role on $SERVICE_ACCOUNT_EMAIL"
  gcloud iam service-accounts add-iam-policy-binding "$SERVICE_ACCOUNT_EMAIL" \
  --member="$CALLER" \
  --role="roles/iam.serviceAccountUser" \
  --project="$PROJECT_ID" \
  --quiet
}

create_instance_template() {
    echo "Creating VM instance template for Managed Instance Group..."
    gcloud compute instance-templates create "$INSTANCE_TEMPLATE_NAME" \
        --machine-type=$MACHINE_TYPE \
        --image-family=$IMAGE_TYPE \
        --image-project=$IMAGE_PROJECT \
        --scopes=https://www.googleapis.com/auth/cloud-platform \
        --service-account="$SERVICE_ACCOUNT_EMAIL" \
        --metadata-from-file startup-script=startup.sh \
        --metadata git-branch="${GIT_BRANCH}",deploy-user="${GITLAB_DEPLOY_USER}",deploy-token="${GITLAB_DEPLOY_TOKEN}",sql-ip="${SQL_IP}",sql-password="${DB_PASSWORD}",resend-token="${RESEND_TOKEN}",gemini-token="${GEMINI_TOKEN}",gemeente-api="${GEMEENTE_API}",redis-host="${REDIS_HOST}",redis-port="${REDIS_PORT}",redis-auth="${REDIS_AUTH}",deelgemeente-api="${DEELGEMEENTE_API}" \
        --tags=$TARGET_TAG || echo "Error during creation of instance template, attempting to skip and continue"
        #|| handle_error "Failed to create instance template."
}

create_managed_instance_group() {
    echo "Creating managed instance group."
    gcloud compute instance-groups managed create "$INSTANCE_GROUP_NAME" \
        --base-instance-name="$BASE_INSTANCE_NAME" \
        --size=$INSTANCE_GROUP_SIZE \
        --template="$INSTANCE_TEMPLATE_NAME" \
        --region="$REGION" || echo "Failed to create instance group"
}

configure_http_https_firewall_rule() {
    echo "Creating HTTP/HTTPS firewall rule..."
    gcloud compute firewall-rules create "$HTTP_FIREWALL_RULE" \
    --network=default \
    --allow tcp:80 \
    --target-tags $TARGET_TAG \
    --direction INGRESS \
    --priority 1000 \
    --description="${HTTP_FIREWALL_RULE_DESCRIPTION}" \
    --source-ranges=35.191.0.0/16,130.211.0.0/22 || echo "Failed to create firewall rules"

    # eventueel health check nog op aparte poort maar lijkt me voldoende als enkel HTTP binnen het netwerk van google toegelaten wordt om hier ook ineens de health check op te doen?
}

configure_autoscaling() {
    echo "Configuring autoscaling..."
    gcloud compute instance-groups managed set-autoscaling $INSTANCE_GROUP_NAME \
        --region=$REGION \
        --max-num-replicas=$MAX_NUM_REPLICAS \
        --target-cpu-utilization=$TARGET_CPU_UTILIZATION || echo "Failed to create autoscaling"
}

create_bucket() {
    if gcloud storage buckets list --project="$PROJECT_ID" | grep -q $BUCKET_NAME; then
        echo "Bucket $BUCKET_NAME already exists. Skipping..."
    else
        echo "Creating bucket..."
        gcloud storage buckets create gs://$BUCKET_NAME \
            --project="$PROJECT_ID" \
            --location=$BUCKET_LOCATION \
            --uniform-bucket-level-access
    fi

    # moet er hier nog iets anders gedaan worden voorlopig?
}

create_ssl_certificate() {
    echo "Creating Certificate Manager wildcard cert for $DNS_NAME…"
    gcloud certificate-manager certificates create "$CERTIFICATE_NAME" \
        --location=global \
        --domains="$RECORD_BASE,$RECORD_WILDCARD" \
        --dns-authorizations="$DNS_AUTH_NAME" \
        || echo "Failed to create CM wildcard cert"
}

wait_for_cert() {
  echo -n "⏳ Waiting for CM cert $CERTIFICATE_NAME to become ACTIVE"
  local count=0 state
  until state=$(gcloud certificate-manager certificates describe "$CERTIFICATE_NAME" \
                     --location=global \
                     --format="get(managed.state)") \
        && [[ $state == "ACTIVE" ]]; do
    if (( count > TIMEOUT )); then
      echo
      #handle_error "Timeout waiting for CM cert (state: $state)"
    fi
    echo -n "."
    sleep 15
    ((count++))
  done
  echo " — ACTIVE!"
}

create_health_check() {
    echo "Creating health check for VMs"
    gcloud compute health-checks create http $HEALTH_CHECK_NAME \
        --request-path="/" \
        --port=$HEALTH_CHECK_PORT || echo "Failed to create health check"
}

set_named_port() {
    echo "Configuring ports..."
    gcloud compute instance-groups managed set-named-ports $INSTANCE_GROUP_NAME \
        --named-ports=http:80 \
        --region="$REGION" || echo "Failed to set named ports"
}

create_backend() {
    # backend in deze betekenis = de service die ervoor gaat zorgen hoe inkomend verkeer gerouteert zal worden naar de verschillende VM instances die we opstarten
    echo "Creating backend service"
    gcloud compute backend-services create $BACKEND_SERVICE_NAME \
        --protocol=HTTP \
        --health-checks="$HEALTH_CHECK_NAME"\
        --port-name=http \
        --global || echo "Skipping"

    gcloud compute backend-services add-backend $BACKEND_SERVICE_NAME \
        --instance-group="$INSTANCE_GROUP_NAME" \
        --instance-group-region="$REGION" \
        --global

    gcloud compute url-maps create $URL_MAP \
        --default-service=$BACKEND_SERVICE_NAME
}

create_http_proxy() {
    echo "Creating HTTP proxy..."
    gcloud compute target-http-proxies create "$HTTP_PROXY_NAME" \
        --url-map="$URL_MAP"
}

configure_http_forwarding_rule() {
    echo "Creating HTTP forwarding rule..."
    gcloud compute forwarding-rules create $HTTP_FORWARDING_RULE_NAME \
        --global \
        --address=$LB_IP_NAME \
        --target-http-proxy=$HTTP_PROXY_NAME \
        --ports=80
}

create_reserved_ip() {
    echo "Ensuring reserved static IP exists..."
    if gcloud compute addresses describe $LB_IP_NAME --global &>/dev/null; then
    EXISTING_IP=$(gcloud compute addresses describe $LB_IP_NAME \
    --global --format="value(address)")
    echo "$LB_IP_NAME is already reserved at $EXISTING_IP"
    else
        echo "Creating reserved IP..."
        gcloud compute addresses create $LB_IP_NAME \
            --global \
            --project="$PROJECT_ID"
    fi
}

create_https_proxy() {
    echo "Creating HTTPS proxy..."
    gcloud compute target-https-proxies create $HTTPS_PROXY_NAME \
        --url-map="$URL_MAP" \
        --certificate-map="$CERT_MAP_NAME" \
        --global 
        #|| handle_error "Failed to create HTTPS proxy"
}

configure_https_forwarding_rule() {
    echo "Creating HTTPS forwarding rule..."
    gcloud compute forwarding-rules create $HTTPS_FORWARDING_RULE_NAME \
     --global \
     --address="$LB_IP_NAME" \
     --target-https-proxy="$TARGET_HTTPS_PROXY" \
     --ports=443

     LB_IP=$(gcloud compute forwarding-rules describe $HTTPS_FORWARDING_RULE_NAME \
         --global --format="value(IPAddress)")
    echo "Your public Load‑Balancer IP is: $LB_IP"

}


create_database_instance() {
  echo "Creating Cloud SQL Postgres instance."
  # tijdelijke lijn code omdat ik anders geen users kan maken via CLI op de databank, geen idee waarom
    gcloud projects add-iam-policy-binding $PROJECT_ID \
        --member="user:${CURRENT_ACCOUNT}" \
        --role="roles/cloudsql.admin" \
        --quiet \
        --condition=None

     gcloud sql instances create $SQL_INSTANCE_NAME \
    --database-version=$DB_VERSION \
    --region "$REGION" \
    --tier="$DB_TIER" \
    --availability-type=REGIONAL \
    --project="$PROJECT_ID" \
    --edition=ENTERPRISE \
    --network="$NETWORK" || echo "Exists already, skipping"
}


wait_for_sql_ip() {
  echo -n "Waiting for private IP… "
until SQL_IP=$(
         gcloud sql instances describe $SQL_INSTANCE_NAME \
           --format='value(ipAddresses[1].ipAddress)'
       ) && [[ -n "$SQL_IP" ]]; do
  echo -n "."
  sleep 5
done
echo " done."   
echo "Cloud SQL private IP: $SQL_IP"
}

create_db_password_secret() {
  echo "Setting up database password secret $DB_PASSWORD_SECRET..."
  if ! $AUTO_GEN; then
    echo "Using custom-supplied password"
    DB_PASSWORD="$CUSTOM_DB_PASSWORD"
  else
    echo "No password was supplied. A password for the app will be auto-generated."
    DB_PASSWORD=""
  fi
  if gcloud secrets describe $DB_PASSWORD_SECRET &>/dev/null; then
    if ! $AUTO_GEN; then
      echo "Secret exists, adding new version with custom password."
      echo -n "$DB_PASSWORD" | \
        gcloud secrets versions add $DB_PASSWORD_SECRET \
          --data-file=- \
          --quiet
    else
      echo "Database secret already exists. Skipping this step."
    fi
  else 
    if $AUTO_GEN; then
      echo "No secret found: generating random password and creating the secret."
      DB_PASSWORD="$(openssl rand -base64 18)"
    else
      echo "No secret found: creating with custom password."
    fi
    echo -n "$DB_PASSWORD" | \
      gcloud secrets create $DB_PASSWORD_SECRET \
        --data-file=- \
        --replication-policy="automatic"
    echo "Secret $DB_PASSWORD_SECRET created"
  fi

  DB_PASSWORD=$(gcloud secrets versions access latest --secret="burgerpanel-db-password")
}

create_database_in_instance() {
  echo "Creating database in instance $SQL_INSTANCE_NAME..."
  gcloud sql databases create "$DATABASE_NAME" \
   --instance="$SQL_INSTANCE_NAME" \
   --quiet || echo "Database already exists, skipping."
  if gcloud sql users list --instance="$SQL_INSTANCE_NAME" \
    --filter="name:$DB_USER_NAME" --format="value(name)" | grep -q .; then
      echo "SQL user $DB_USER_NAME already exists. Password will remain unchanged."
  else
    echo "Creating $DB_USER_NAME on instance $SQL_INSTANCE_NAME..."
    gcloud sql users create $DB_USER_NAME \
      --instance="$SQL_INSTANCE_NAME" \
      --host='%' \
      --password="$DB_PASSWORD"
    echo "Created SQL user appuser."
  fi
}

ensure_dns_zone() {
    if ! gcloud dns managed-zones describe "$ZONE_NAME" --format="value(name)" &>/dev/null; then
    echo "Creating Cloud DNS managed zone '$ZONE_NAME'…"
    gcloud dns managed-zones create "$ZONE_NAME" \
      --dns-name="$DNS_NAME" \
      --description="Managed zone for $DNS_NAME"
  else
    echo "📂 DNS zone $ZONE_NAME already exists"
  fi
}

create_dns_authorization() {
    echo "Creating DNS authorization $DNS_AUTH_NAME for $DNS_NAME…"
  if ! gcloud certificate-manager dns-authorizations describe "$DNS_AUTH_NAME" \
       --location=global &>/dev/null; then

    gcloud certificate-manager dns-authorizations create "$DNS_AUTH_NAME" \
      --domain="${DNS_NAME%\.}" \
      --location=global \
      #|| handle_error "Failed to create DNS authorization"
  else
    echo "DNS authorization $DNS_AUTH_NAME already exists"
  fi

  # fetch the CNAME record you need to add
  record=$(gcloud certificate-manager dns-authorizations describe "$DNS_AUTH_NAME" \
    --location=global \
    --format="value(dnsResourceRecord.name,dnsResourceRecord.type,dnsResourceRecord.data)")

  name=$(echo "$record"  | awk '{print $1}')
  type=$(echo "$record"  | awk '{print $2}')
  data=$(echo "$record"  | awk '{print $3}')

  echo "Ensuring DNS record $name → $data in zone $ZONE_NAME"
  gcloud dns record-sets transaction start --zone="$ZONE_NAME"
  # remove any old challenge
  old=$(gcloud dns record-sets list --zone="$ZONE_NAME" \
    --name="$name" --type="$type" --format="value(rrdatas)")
  if [[ -n "$old" ]]; then
    gcloud dns record-sets transaction remove \
      --zone="$ZONE_NAME" \
      --name="$name" \
      --type="$type" \
      --ttl="$TTL" \
      $old
  fi
  gcloud dns record-sets transaction add \
    --zone="$ZONE_NAME" \
    --name="$name" \
    --type="$type" \
    --ttl="$TTL" \
    $data
  gcloud dns record-sets transaction execute --zone="$ZONE_NAME"
}

create_certificate_map() {
  echo "Creating Certificate Map $CERT_MAP_NAME…"
  if ! gcloud certificate-manager maps describe "$CERT_MAP_NAME" \
       --location=global &>/dev/null; then

    gcloud certificate-manager maps create "$CERT_MAP_NAME" \
      --location=global \
      #|| handle_error "Failed to create Certificate Map $CERT_MAP_NAME"
  else
    echo "Certificate Map $CERT_MAP_NAME already exists"
  fi
}

create_certificate_map_entry() {
  echo "Creating Map Entry $MAP_ENTRY_NAME in $CERT_MAP_NAME…"
  if ! gcloud certificate-manager maps entries describe "$MAP_ENTRY_NAME" \
       --map="$CERT_MAP_NAME" --location=global &>/dev/null; then

    gcloud certificate-manager maps entries create "$MAP_ENTRY_NAME" \
      --map="$CERT_MAP_NAME" \
      --location=global \
      --certificates="$CERTIFICATE_NAME" \
      --hostname="$RECORD_BASE" \
      --hostname="$RECORD_WILDCARD" \
      #|| handle_error "Failed to create Map Entry $MAP_ENTRY_NAME"
  else
    echo "Map Entry $MAP_ENTRY_NAME already exists in $CERT_MAP_NAME"
  fi
}

update_cloudflare_dns() {
  local name=$1
  local ip=$2

  # see if a record already exists
  local existing=$(curl -s -X GET "https://api.cloudflare.com/client/v4/zones/${CLOUDFLARE_ZONE_ID}/dns_records?type=A&name=${name}" \
    -H "Authorization: Bearer ${CLOUDFLARE_TOKEN}" \
    -H "Content-Type: application/json" \
    | jq -r '.result[0].id')

  if [[ "$existing" != "null" && -n "$existing" ]]; then
    echo "Updating Cloudflare A record for ${name} → ${ip}"
    curl -s -X PUT "https://api.cloudflare.com/client/v4/zones/${CLOUDFLARE_ZONE_ID}/dns_records/${existing}" \
      -H "Authorization: Bearer ${CLOUDFLARE_TOKEN}" \
      -H "Content-Type: application/json" \
      --data "{\"type\":\"A\",\"name\":\"${name}\",\"content\":\"${ip}\",\"ttl\":1,\"proxied\":true}" \
      | jq
  else
    echo "Creating Cloudflare A record for ${name} → ${ip}"
    curl -s -X POST "https://api.cloudflare.com/client/v4/zones/${CLOUDFLARE_ZONE_ID}/dns_records" \
      -H "Authorization: Bearer ${CLOUDFLARE_TOKEN}" \
      -H "Content-Type: application/json" \
      --data "{\"type\":\"A\",\"name\":\"${name}\",\"content\":\"${ip}\",\"ttl\":1,\"proxied\":true}" \
      | jq
  fi
}

update_cloudflare_dns_challenge() {
  local rec
  rec=$(gcloud certificate-manager dns-authorizations describe "$DNS_AUTH_NAME" \
    --location=global \
    --format="value(dnsResourceRecord.name,dnsResourceRecord.type,dnsResourceRecord.data)")

  local name type data
  read -r name type data <<< "$rec"

  echo "Upserting DNS challenge CNAME: $name -> $data"

  local existing
  existing=$(curl -s -X GET "https://api.cloudflare.com/client/v4/zones/${CLOUDFLARE_ZONE_ID}/dns_records?type=${type}&name=${name}" \
    -H "Authorization: Bearer ${CLOUDFLARE_TOKEN}" \
    -H "Content-Type: application/json" \
    | jq -r '.result[0].id')

  
  local payload
  payload=$( jq -nc \
    --arg type "$type" \
    --arg name "$name" \
    --arg content "$data" \
    '{type: $type, name: $name, content: $content, ttl: 120, proxied: false}' )


  if [[ -n "$existing" && "$existing" != "null" ]]; then
    curl -s -X PUT "https://api.cloudflare.com/client/v4/zones/${CLOUDFLARE_ZONE_ID}/dns_records/${existing}" \
      -H "Authorization: Bearer ${CLOUDFLARE_TOKEN}" \
      -H "Content-Type: application/json" \
      --data "$payload" \
      | jq -r '.success'
  else
    curl -s -X POST "https://api.cloudflare.com/client/v4/zones/${CLOUDFLARE_ZONE_ID}/dns_records" \
      -H "Authorization: Bearer ${CLOUDFLARE_TOKEN}" \
      -H "Content-Type: application/json" \
      --data "$payload" \
      | jq -r '.success'
  fi
}


main() {
  echo "Starting deployment..."

  show_creators

  check_prerequisites

  check_gcloud_installation
  create_project
  link_billing
  enable_apis
  create_bucket_service_account
  create_env_secret
  setup_private_ip_peering
  create_redis_datastore
  extract_redis_info
  store_redis_secret
  create_bucket
  create_database_instance

  wait_for_sql_ip
  create_db_password_secret
  create_database_in_instance

  create_instance_template
  create_managed_instance_group

  configure_autoscaling
  configure_http_https_firewall_rule
  create_reserved_ip

  ensure_dns_zone
  create_dns_authorization
  update_cloudflare_dns_challenge
  create_ssl_certificate

  create_certificate_map
  create_certificate_map_entry

  create_health_check
  set_named_port

  create_backend
  create_http_proxy
  configure_http_forwarding_rule
  create_https_proxy
  configure_https_forwarding_rule


  # call it for both base and wildcard:
  for NAME in "$RECORD_BASE" "$RECORD_WILDCARD"; do
    update_cloudflare_dns "${NAME}" "${LB_IP}"
  done

  echo "Deployment completed! Certificate Manager might still be pending for a while until the certificate gets verified. This can take upwards of 20 minutes."
  echo "View the website at https://citizenpanel.net"
}

main