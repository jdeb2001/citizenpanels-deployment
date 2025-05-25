#!/bin/bash
set -e

# Load configuration
source ./config.sh

# Delete forwarding rules
delete_forwarding_rules() {
  echo "Deleting HTTPS forwarding rule: $HTTPS_FORWARDING_RULE_NAME..."
  gcloud compute forwarding-rules delete "$HTTPS_FORWARDING_RULE_NAME" \
  --global --quiet || echo "Skipping $HTTPS_FORWARDING_RULE_NAME, not found."
}

# Delete proxies
delete_proxies() {
  echo "Deleting HTTPS proxy: $HTTPS_PROXY_NAME..."
  gcloud compute target-https-proxies delete "$HTTPS_PROXY_NAME" \
  --global --quiet || echo "Skipping $HTTPS_PROXY_NAME, not found."
}

# Delete URL map
delete_url_map() {
  echo "Deleting URL map: $URL_MAP..."
  gcloud compute url-maps delete "$URL_MAP" --global --quiet || echo "Skipping $URL_MAP, not found."
}

# Delete backend service
delete_backend_service() {
  echo "Deleting backend service: $BACKEND_SERVICE_NAME..."
  gcloud compute backend-services delete "$BACKEND_SERVICE_NAME" --global --quiet \
  || echo "Skipping $BACKEND_SERVICE_NAME, not found."
}

# Delete health check
delete_health_check() {
  echo "Deleting health check: $HEALTH_CHECK_NAME..."
  gcloud compute health-checks delete "$HEALTH_CHECK_NAME" --quiet || echo "Skipping $HEALTH_CHECK_NAME, not found."
}

# Delete managed instance group and template
delete_instance_group() {
  echo "Deleting managed instance group: $INSTANCE_GROUP_NAME..."
  gcloud compute instance-groups managed delete "$INSTANCE_GROUP_NAME" --region "$REGION" --quiet || echo "Skipping $INSTANCE_GROUP_NAME, not found."

  echo "Deleting instance template: $INSTANCE_TEMPLATE_NAME..."
  gcloud compute instance-templates delete "$INSTANCE_TEMPLATE_NAME" --quiet \
  || echo "Skipping $INSTANCE_TEMPLATE_NAME, not found."
}

# Delete firewall rules
delete_firewall_rules() {
  echo "Deleting HTTP firewall rule: $HTTP_FIREWALL_RULE..."
  gcloud compute firewall-rules delete "$HTTP_FIREWALL_RULE" --quiet \
  || echo "Skipping $HTTP_FIREWALL_RULE, not found."
}

# Delete CM certificate
delete_cm_certificate() {
  echo "Deleting Certificate Manager certificate: $CERTIFICATE_NAME..."
  gcloud certificate-manager certificates delete "$CERTIFICATE_NAME" \
   --location=global --quiet \
  || echo "Skipping CM cert $CERTIFICATE_NAME, not found."
}

# Delete certificate map entry and map
delete_certificate_map_resources() {
  echo "Deleting Certificate Map entry: $MAP_ENTRY_NAME..."
  gcloud certificate-manager maps entries delete "$MAP_ENTRY_NAME" \
   --map="$CERT_MAP_NAME" --location=global --quiet \
    || echo "Skipping map entry $MAP_ENTRY_NAME, not found."

  echo "Deleting Certificate Map entry: $APEX_MAP_ENTRY_NAME…"
  gcloud certificate-manager maps entries delete "$APEX_MAP_ENTRY_NAME" \
    --map="$CERT_MAP_NAME" --location=global --quiet \
    || echo "Skipping map entry $APEX_MAP_ENTRY_NAME, not found."

  echo "Deleting Certificate Map: $CERT_MAP_NAME..."
  gcloud certificate-manager maps delete "$CERT_MAP_NAME" \
   --location=global --quiet \
  || echo "Skipping map $CERT_MAP_NAME, not found."
}

# Delete DNS authorization
delete_dns_authorization() {
  echo "Deleting DNS authorization: $DNS_AUTH_NAME..."
  gcloud certificate-manager dns-authorizations delete "$DNS_AUTH_NAME" \
  --location=global --quiet \
  || echo "Skipping DNS auth $DNS_AUTH_NAME, not found."
}

delete_dns_records() {
  LB_IP=$(gcloud compute addresses describe "$LB_IP_NAME" \
    --global --format="value(address)" 2>/dev/null || echo "")

  if [[ -n "$LB_IP" ]]; then
    echo "Deleting apex A record for $RECORD_BASE → $LB_IP"
    gcloud dns record-sets delete "$RECORD_BASE." --type=A --zone="$ZONE_NAME" \
      --rrdatas="$LB_IP" --quiet || echo "Apex record not present."

    echo "Deleting wildcard A record for *.$RECORD_BASE → $LB_IP"
    gcloud dns record-sets delete "*.$RECORD_BASE." --type=A --zone="$ZONE_NAME" \
      --rrdatas="$LB_IP" --quiet || echo "Wildcard record not present."
  else
    echo "Could not fetch LB_IP; skipping record removal."
  fi
}

# Delete DNS zone
delete_dns_zone() {
  echo "Deleting Cloud DNS zone: $ZONE_NAME..."
  gcloud dns managed-zones delete "$ZONE_NAME" --quiet \
  || echo "Skipping DNS zone $ZONE_NAME, not found."
}

# Delete reserved IP
delete_reserved_ip() {
  echo "Deleting reserved static IP: $LB_IP_NAME..."
  gcloud compute addresses delete "$LB_IP_NAME" --global --quiet \
  || echo "Skipping $LB_IP_NAME, not found."
}

# Delete storage bucket
delete_storage_bucket() {
  echo "Deleting storage bucket: $BUCKET_NAME..."
  gcloud storage buckets delete "gs://$BUCKET_NAME" --quiet \
  || echo "Skipping bucket $BUCKET_NAME, not found."
}

# Delete Cloud SQL instance
delete_database() {
  echo "Deleting Cloud SQL instance: $SQL_INSTANCE_NAME..."
  gcloud sql instances delete "$SQL_INSTANCE_NAME" --quiet || echo "Skipping SQL instance $SQL_INSTANCE_NAME, not found."
}

# Delete private IP peering
delete_private_ip_peering() {
  echo "Deleting private service networking peering on network: $NETWORK..."
  gcloud services vpc-peerings delete --service=servicenetworking.googleapis.com --network="$NETWORK" --quiet \
  || echo "Skipping peering, not found."

  echo "Deleting reserved peering range: google-managed-services-default..."
  gcloud compute addresses delete "google-managed-services-default" --global --quiet \
  || echo "Skipping reserved range, not found."
}

delete_db_password_secret() {
  echo "Deleting Secret Manager secret $DB_PASSWORD_SECRET..."
  gcloud secrets delete "$DB_PASSWORD_SECRET" --quiet || echo "Skipping secret $DB_PASSWORD_SECRET"
}

delete_redis_secret() {
  echo "Deleting Secret Manager secret: redis-auth-secret"
  gcloud secrets delete "redis-auth-secret" --quiet \
    || echo "Skipping secret"
}

delete_redis_instance() {
  echo "Deleting Redis instance: redis-instance..."
  gcloud redis instances delete "redis-instance" \
    --region=europe-west1 --quiet \
    || echo "Skipping redis-instance, not found"
}

echo "Starting destruction of resources..."
delete_forwarding_rules
delete_proxies
delete_url_map
delete_backend_service
delete_health_check
delete_instance_group
delete_firewall_rules


delete_certificate_map_resources
delete_cm_certificate
if gcloud certificate-manager dns-authorizations describe "$DNS_AUTH_NAME" \
     --location=global &>/dev/null; then
  delete_dns_authorization
else
  echo "DNS auth $DNS_AUTH_NAME not present, skipping."
fi
delete_dns_records

if gcloud dns managed-zones describe "$ZONE_NAME" &>/dev/null; then
  delete_dns_zone
else
  echo "Managed zone $ZONE_NAME not present, skipping."
fi

delete_reserved_ip

delete_database
delete_db_password_secret
delete_redis_secret
delete_redis_instance
delete_private_ip_peering
delete_storage_bucket

echo "Resource destruction completed."
