#!/bin/bash
source ./config.sh
source ./gcloud.sh

# TODO: deze functie gebruiken om betere error afhandeling te kunnen implementeren (important voor production readiness)
check_resource_exists() {
    local resource_type=$1
    local resource_name=$2
    local region=$3

    local command="gcloud $resource_type describe $resource_name"
    if [[ -n "$region" ]]; then
        command+=" --region=$region"
    elif [[ $resource_type == *"storage"* ]]; then
        # For storage buckets, no need to specify global
        :
    else
        # For other resources, add --global
        command+=" --global"
    fi

    gcloud_output=$(eval "$command" 2>&1)

    if [[ $gcloud_output == *"was not found"* ]]; then
        echo -e "\e[32mCreating resource '$resource_name'...\e[0m"
        return 0  
    elif [[ $gcloud_output == *"ERROR"* ]]; then
        echo -e "\e[31mAn error occurred while checking the existence of '$resource_name': $gcloud_output\e[0m"
        return 2  
    else
        echo -e "\e[33mResource $resource_name already exists\e[0m"  
        return 1
    fi
}

handle_error() {
    echo "Error: $1"
    exit 1
}

# install_google_cloud() {
#     if ! which gcloud > /dev/null
#     then
#         echo "Google Cloud CLI not found. Installing now."
#         curl -O https://dl.google.com/dl/cloudsdk/channels/rapid/downloads/google-cloud-cli-linux-x86_64.tar.gz
#         tar -xf google-cloud-cli-linux-x86_64.tar.gz
#         ./google-cloud-sdk/install.sh
#         gcloud auth login
#         rm -f google-cloud-cli-linux-x86_64.tar.gz
#         echo "Google Cloud CLI installation complete."
#     else
#         echo "Google Cloud CLI already installed. Skipping this step."
#     fi
# }

enable_apis() {
    echo "Enabling necessary APIs in Google Cloud project..."
    gcloud services enable sqladmin.googleapis.com \
    servicenetworking.googleapis.com \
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

setup_private_ip_peering() {
    local NETWORK="${NETWORK:-default}"
    local SERVICE="servicenetworking.googleapis.com"
    local RANGE_NAME="google-managed-services-default"
    local CIDR="10.10.0.0/24"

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
      echo "    Creating reserved range $CIDR as $RANGE_NAME…"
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


# TODO: Google Cloud-installatie naar apart script verhuizen?

# voor standalone vms, functie die niet echt meer nodig is
create_vms() {
    echo "Creating Compute Instance VM and linking startup.sh..."
    gcloud compute instances create "$VM_NAME" \
    --zone "$ZONE" \
    --machine-type "$MACHINE_TYPE" \
    --image-family "$IMAGE_TYPE" \
    --image-project "$IMAGE_PROJECT" \
    --tags http-server,https-server \
    --metadata-from-file startup-script=startup.sh \
    --metadata deploy-user="${DEPLOY_USER}",deploy-token="${DEPLOY_TOKEN}",project-id="${PROJECT_ID}",region="${REGION}",sql-instance-name="${SQL_INSTANCE_NAME}",resend-token="${RESEND_TOKEN}"\
    --service-account gitlab-9a4fa16202962446e8f965@ip1-deployment-451218.iam.gserviceaccount.com 
}

# voor meerdere VMs
create_instance_template() {
    echo "Creating VM instance template for Managed Instance Group..."
    gcloud compute instance-templates create "$INSTANCE_TEMPLATE_NAME" \
        --machine-type=$MACHINE_TYPE \
        --image-family=$IMAGE_TYPE \
        --image-project=$IMAGE_PROJECT \
        --metadata-from-file startup-script=startup.sh \
        --metadata deploy-user="${DEPLOY_USER},deploy-token=${DEPLOY_TOKEN},sql-ip=${SQL_IP},sql-password=${DB_PASSWORD}"  \
        --tags=webserver 
        #|| handle_error "Failed to create instance template."
}

create_managed_instance_group() {
    echo "Creating managed instance group."
    gcloud compute instance-groups managed create $INSTANCE_GROUP_NAME \
        --base-instance-name="$BASE_INSTANCE_NAME" \
        --size=$INSTANCE_GROUP_SIZE \
        --template="$INSTANCE_TEMPLATE_NAME" \
        --zone="$ZONE" 
}

configure_http_https_firewall_rule() {
    echo "Creating HTTP/HTTPS firewall rule..."
    gcloud compute firewall-rules create "$HTTP_FIREWALL_RULE" \
    --allow tcp:80 \
    --target-tags webserver \
    --direction INGRESS \
    --priority 1000 \
    --description="Allow HTTP traffic for the .NET web application." \
    --source-ranges=0.0.0.0/0

  echo "Creating HTTPS firewall rule..."
  gcloud compute firewall-rules create "$HTTPS_FIREWALL_RULE" \
    --allow tcp:443 \
    --target-tags webserver \
    --direction INGRESS \
    --priority 1000 \
    --description="Allow HTTPS traffic for the .NET web application." \
    --source-ranges=0.0.0.0/0

  echo "Creating health-check firewall rule..."
  gcloud compute firewall-rules create "$HEALTH_CHECK_RULE" \
    --rules tcp:5000 \
    --direction INGRESS \
    --action=ALLOW \
    --source-ranges=35.191.0.0/16,130.211.0.0/22 \
    --target-tags=webserver

}

configure_autoscaling() {
    echo "Configuring autoscaling..."
    gcloud compute instance-groups managed set-autoscaling $INSTANCE_GROUP_NAME \
        --zone=$ZONE \
        --max-num-replicas=$MAX_NUM_REPLICAS \
        --target-cpu-utilization=$TARGET_CPU_UTILIZATION
}

create_bucket() {
    if gcloud storage buckets list --project="$PROJECT_ID" | grep -q $BUCKET_NAME; then
        echo "Bucket $BUCKET_NAME already exists. Skipping..."
    else
        echo "Creating bucket..."
        gcloud storage buckets create gs://$BUCKET_NAME \
            --project="$PROJECT_ID"
    fi

    # moet er hier nog iets anders gedaan worden voorlopig?
}

create_ssl_certificate() {
    echo "🔐 Creating CM wildcard cert for $DNS_NAME…"

    # DEBUG — print out the raw gcloud call
    echo "DEBUG: gcloud certificate-manager certificates create $CERTIFICATE_NAME \\"
    echo "       --domains=$RECORD_BASE,$RECORD_WILDCARD \\"
    echo "       --dns-authorizations=$DNS_AUTH_NAME \\"
    echo "       --location=global"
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
        --port=80
        # TODO: check dat deze poort zeker klopt
}

set_named_port() {
    echo "Configuring ports..."
    gcloud compute instance-groups managed set-named-ports $INSTANCE_GROUP_NAME \
        --named-ports=http:80 \
        --zone="$ZONE"
}

create_backend() {
    # backend in deze betekenis = de service die ervoor gaat zorgen hoe inkomend verkeer gerouteert zal worden naar de verschillende VM instances die we opstarten
    echo "Creating backend service"
    gcloud compute backend-services create $BACKEND_SERVICE_NAME \
        --protocol=HTTP \
        --health-checks="$HEALTH_CHECK_NAME"\
        --port-name=http \
        --global

    gcloud compute backend-services add-backend $BACKEND_SERVICE_NAME \
        --instance-group="$INSTANCE_GROUP_NAME" \
        --instance-group-zone="$INSTANCE_GROUP_ZONE" \
        --global

    gcloud compute url-maps create url-map \
        --default-service=$BACKEND_SERVICE_NAME

    gcloud compute backend-services update $BACKEND_SERVICE_NAME \
      --global \
      --session-affinity=CLIENT_IP
}

create_http_proxy() {
    echo "Creating HTTP proxy..."
    gcloud compute target-http-proxies create "$HTTP_PROXY_NAME" \
        --url-map="$URL_MAP"
}

# methodes rond HTTP gaan waarschijnlijk wegvallen, dit was vooral eerder voor testing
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


create_database() {
    echo "Creating Cloud SQL Postgres instance."
    gcloud projects add-iam-policy-binding $PROJECT_ID \
        --member="user:jules.debbaut@student.kdg.be" \
        --role="roles/cloudsql.admin" \
        --quiet \
        --condition=None

    gcloud sql instances create $SQL_INSTANCE_NAME \
    --database-version=POSTGRES_16 \
    --region "$REGION" \
    --tier="$DB_TIER" \
    --project="$PROJECT_ID" \
    --edition=ENTERPRISE \
    --network="$NETWORK" 

    echo -n "Waiting for private IP… "
until SQL_IP=$(
         gcloud sql instances describe $SQL_INSTANCE_NAME \
           --format='value(ipAddresses[2].ipAddress)'
       ) && [[ -n "$SQL_IP" ]]; do
  echo -n "."
  sleep 5
done
echo " done."

# TODO: nieuwe user zodat VMs hiermee kunnen inloggen

echo "Cloud SQL private IP: $SQL_IP"

    echo "Creating database in instance $SQL_INSTANCE_NAME..."
    gcloud sql databases create "$DATABASE_NAME" --instance="$SQL_INSTANCE_NAME"

    echo "Creating appuser on instance $SQL_INSTANCE_NAME..."
    DB_PASSWORD="$(openssl rand -base64 18)"
    gcloud sql users create appuser \
    --instance="$SQL_INSTANCE_NAME" \
    --host='%' \
    --password="${DB_PASSWORD}"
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

create_dns_a_record() {
  LB_IP=$(gcloud compute addresses describe lb-ip \
    --global --format="value(address)")
  for NAME in "$RECORD_BASE" "$RECORD_WILDCARD"; do
  echo "Updating A record $NAME → $LB_IP in zone $ZONE_NAME"
  gcloud dns record-sets transaction start --zone="$ZONE_NAME"
  EXISTING=$(gcloud dns record-sets list \
    --zone="$ZONE_NAME" \
    --name="$NAME" \
    --type=A \
    --format="value(rrdatas)")
  if [[ -n "$EXISTING" ]]; then
    gcloud dns record-sets transaction remove \
      --zone="$ZONE_NAME" \
      --name="$NAME" \
      --type=A \
      --ttl="$TTL" \
      $EXISTING
  fi
  gcloud dns record-sets transaction add \
    --zone="$ZONE_NAME" \
    --name="$NAME" \
    --type=A \
    --ttl="$TTL" \
    $LB_IP
  gcloud dns record-sets transaction execute --zone="$ZONE_NAME"
done
}

create_dns_authorization() {
    echo "➕ Creating DNS authorization $DNS_AUTH_NAME for $DNS_NAME…"
  if ! gcloud certificate-manager dns-authorizations describe "$DNS_AUTH_NAME" \
       --location=global &>/dev/null; then

    gcloud certificate-manager dns-authorizations create "$DNS_AUTH_NAME" \
      --domain="${DNS_NAME%\.}" \
      --location=global \
      #|| handle_error "Failed to create DNS authorization"
  else
    echo "🔍 DNS authorization $DNS_AUTH_NAME already exists"
  fi

  # fetch the CNAME record you need to add
  record=$(gcloud certificate-manager dns-authorizations describe "$DNS_AUTH_NAME" \
    --location=global \
    --format="value(dnsResourceRecord.name,dnsResourceRecord.type,dnsResourceRecord.data)")

  name=$(echo "$record"  | awk '{print $1}')
  type=$(echo "$record"  | awk '{print $2}')
  data=$(echo "$record"  | awk '{print $3}')

  echo "🔄 Ensuring DNS record $name → $data in zone $ZONE_NAME"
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
    echo "🔍 Certificate Map $CERT_MAP_NAME already exists"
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
#TODO: Google Cloud VM en SQL instance op private network zetten

#TODO: AI-implementatie in Google Cloud

# gcloud sql instances patch "$SQL_INSTANCE_NAME" --authorized-networks=<SUBNET>
echo "Starting deployment..."

# install_google_cloud
check_gcloud_installation
enable_apis
setup_private_ip_peering
create_bucket
wait
create_database
create_instance_template
create_managed_instance_group
configure_autoscaling
configure_http_https_firewall_rule
create_reserved_ip
wait


ensure_dns_zone
create_dns_authorization
create_ssl_certificate
# wait_for_cert && echo "CM cert is ACTIVE"
create_certificate_map
create_certificate_map_entry
create_dns_a_record
create_health_check
set_named_port
create_backend
create_http_proxy
configure_http_forwarding_rule

# wait_for_cert
create_https_proxy
configure_https_forwarding_rule

# voor standalone VM testing:
# create_vms

echo "Your managed certificate is still provisioning and the site won't be immediately available just yet."
echo "If you wish to view this flipping to ACTIVE, then run:"
echo "watch -n30 gcloud compute ssl-certificates describe managed-cert --global"
echo "Once it is active, a new cert will be served on https://citizenpanel.site."
echo "Deployment completed!"
