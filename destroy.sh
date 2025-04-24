#!/bin/bash
set -e

source ./config.sh

# TODO: move to config.sh
PROJECT_ID=$(gcloud config get-value project)
ZONE='europe-west1-b'

HTTPS_FORWARDING_RULE='https-forwarding-rule'
HTTP_FORWARDING_RULE='forwarding-rule'

HTTPS_PROXY='https-proxy'
HTTP_PROXY='http-proxy'

URL_MAP='url-map'
BACKEND_SERVICE='backend-service'

HEALTH_CHECK='lb-health-check'

SSL_CERTIFICATE='managed-cert'

RESERVED_IP='lb-ip'

FIREWALL_RULE='allow-http-https'
HC_FIREWALL_RULE='allow-hc-5000'

INSTANCE_GROUP_NAME='instance-group'
INSTANCE_TEMPLATE='vm-instance'

BUCKET_NAME='kdg-noname-11-bucket'

SQL_INSTANCE_NAME='dotnet-postgres'

DNS_ZONE="$ZONE_NAME"


PEERING_SERVICE='servicenetworking.googleapis.com'
PEERING_RANGE='google-managed-services-default'

delete_forwarding_rules() {
  echo "Deleting HTTP forwarding rule: $HTTPS_FORWARDING_RULE..."
  gcloud compute forwarding-rules delete "$HTTPS_FORWARDING_RULE" --global --quiet || echo "Skipping $HTTPS_FORWARDING_RULE, not found."
  echo "Deleting HTTPS forwarding rule: $HTTP_FORWARDING_RULE..."
  gcloud compute forwarding-rules delete "$HTTP_FORWARDING_RULE" --global --quiet || echo "Skipping $HTTP_FORWARDING_RULE, not found."
}


delete_proxies() {
  echo "Deleting HTTPS proxy: $HTTPS_PROXY"
  gcloud compute target-https-proxies delete "$HTTPS_PROXY" --quiet || echo "Skipping $HTTPS_PROXY, not found."
  echo "Deleting HTTP proxy: $HTTP_PROXY"
  gcloud compute target-http-proxies delete "$HTTP_PROXY" --quiet || echo "Skipping $HTTP_PROXY, not found."
}


delete_url_map() {
  echo "Deleting URL map: $URL_MAP"
  gcloud compute url-maps delete "$URL_MAP" --quiet || echo "Skipping $URL_MAP, not found."
}

delete_backend_service() {
  echo "Deleting backend service: $BACKEND_SERVICE"
  gcloud compute backend-services delete "$BACKEND_SERVICE" --global --quiet || echo "Skipping $BACKEND_SERVICE, not found."
}

delete_health_check() {
  echo "Deleting health check: $HEALTH_CHECK"
  gcloud compute health-checks delete "$HEALTH_CHECK" --quiet || echo "Skipping $HEALTH_CHECK, not found."
}

delete_instance_group() {
  echo "Deleting managed instance group: $INSTANCE_GROUP_NAME"
  gcloud compute instance-groups managed delete "$INSTANCE_GROUP_NAME" --zone "$ZONE" --quiet || echo "Skipping instance group $INSTANCE_GROUP_NAME, not found."

  echo "Deleting instance template: $INSTANCE_TEMPLATE" 
  gcloud compute instance-templates delete "$INSTANCE_TEMPLATE" --quiet || echo "Skipping instance template $INSTANCE_TEMPLATE, not found."
}

delete_firewall_rule() {
  echo "Deleting firewall rule: $FIREWALL_RULE"
  gcloud compute firewall-rules delete "$FIREWALL_RULE" \
    --quiet || echo "Skipping $FIREWALL_RULE, not found."

  echo "Deleting health check firewall rule: $HC_FIREWALL_RULE..."
  gcloud compute firewall-rules delete "$HC_FIREWALL_RULE" \
    --quiet || echo "$HC_FIREWALL_RULE not found, skipping"
}

delete_ssl_cert() {
  echo "Deleting SSL certificate: $SSL_CERTIFICATE"
  gcloud compute ssl-certificates delete "$SSL_CERTIFICATE" --global --quiet || echo "Skipping $SSL_CERTIFICATE, not found."
}

delete_reserved_ip() {
  echo "Deleting reserved static IP: $RESERVED_IP" 
  gcloud compute addresses delete "$RESERVED_IP" --global --quiet || echo "Skipping $RESERVED_IP, not found."
}

delete_storage_bucket() {
  echo "Deleting storage bucket: $BUCKET_NAME"
  gcloud storage buckets delete "gs://$BUCKET_NAME" --quiet || echo "Skipping bucket $BUCKET_NAME, not found."
}

delete_db() {
  echo "Deleting Cloud SQL instance: $SQL_INSTANCE_NAME"
  gcloud sql instances delete "$SQL_INSTANCE_NAME" --quiet || echo "Skipping Cloud SQL instance $SQL_INSTANCE_NAME, not found."
}

delete_private_ip_peering() {
  echo "Deleting Private Service Connect peering"
  cloud services vpc-peerings delete \
    --service=servicenetworking.googleapis.com \
    --network="$NETWORK" \
    --quiet || echo "  > peering not found or already removed"

  echo "Deleting reserved peering range"
  gcloud compute addresses delete "google-managed-services-default" --global --quiet \
    || echo "  > reserved range not found, skipping"
}

delete_dns_zone() {
  echo "Deleting Cloud DNS zone: $DNS_ZONE"
  gcloud dns managed-zones delete "$DNS_ZONE" \
    --quiet || echo "Skipping..."
}

echo "Starting destruction of resources..."
delete_forwarding_rules
delete_proxies
delete_url_map
delete_backend_service
delete_health_check
delete_instance_group
delete_firewall_rule
delete_ssl_cert
delete_reserved_ip
delete_storage_bucket
delete_db
delete_private_ip_peering
delete_dns_zone


echo "Resource destruction completed."
