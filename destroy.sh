#!/bin/bash
set -e

# Define resource names (must match your deploy script)
PROJECT_ID=$(gcloud config get-value project)
ZONE='europe-west1-b'

# Load‑balanced front‑end
HTTPS_FORWARDING_RULE='https-forwarding-rule'
HTTP_FORWARDING_RULE='forwarding-rule'
HTTPS_PROXY='https-proxy'
HTTP_PROXY='http-proxy'
URL_MAP='url-map'
BACKEND_SERVICE='backend-service'
HEALTH_CHECK='lb-health-check'
SSL_CERTIFICATE='noname-ssl-certificate'
RESERVED_IP='lb-ip'
FIREWALL_RULE='allow-http-https'

# Compute
INSTANCE_GROUP_NAME='instance-group'
INSTANCE_TEMPLATE='vm-instance'

# Storage
BUCKET_NAME='kdg-noname-11-bucket'

# Database
SQL_INSTANCE_NAME='dotnet-postgres'

# Private‑IP peering
PEERING_SERVICE='servicenetworking.googleapis.com'
PEERING_RANGE='google-managed-services-default'

echo "Starting destruction of resources..."

# 1) Tear down front‑end listeners
echo "Deleting HTTPS forwarding rule: $HTTPS_FORWARDING_RULE"
gcloud compute forwarding-rules delete "$HTTPS_FORWARDING_RULE" --global --quiet || echo "Skipping $HTTPS_FORWARDING_RULE, not found."

echo "Deleting HTTP forwarding rule: $HTTP_FORWARDING_RULE"
gcloud compute forwarding-rules delete "$HTTP_FORWARDING_RULE" --global --quiet || echo "Skipping $HTTP_FORWARDING_RULE, not found."

# 2) Remove target proxies
echo "Deleting HTTPS proxy: $HTTPS_PROXY"
gcloud compute target-https-proxies delete "$HTTPS_PROXY" --quiet || echo "Skipping $HTTPS_PROXY, not found."

echo "Deleting HTTP proxy: $HTTP_PROXY"
gcloud compute target-http-proxies delete "$HTTP_PROXY" --quiet || echo "Skipping $HTTP_PROXY, not found."

# 3) Delete URL map
echo "Deleting URL map: $URL_MAP"
gcloud compute url-maps delete "$URL_MAP" --quiet || echo "Skipping $URL_MAP, not found."

# 4) Delete backend service
echo "Deleting backend service: $BACKEND_SERVICE"
gcloud compute backend-services delete "$BACKEND_SERVICE" --global --quiet || echo "Skipping $BACKEND_SERVICE, not found."

# 5) Delete health check
echo "Deleting health check: $HEALTH_CHECK"
gcloud compute health-checks delete "$HEALTH_CHECK" --quiet || echo "Skipping $HEALTH_CHECK, not found."

# 6) Tear down compute group
echo "Deleting managed instance group: $INSTANCE_GROUP_NAME"
gcloud compute instance-groups managed delete "$INSTANCE_GROUP_NAME" --zone "$ZONE" --quiet || echo "Skipping instance group $INSTANCE_GROUP_NAME, not found."

echo "Deleting instance template: $INSTANCE_TEMPLATE"
gcloud compute instance-templates delete "$INSTANCE_TEMPLATE" --quiet || echo "Skipping instance template $INSTANCE_TEMPLATE, not found."

# 7) Network rules & IP
echo "Deleting firewall rule: $FIREWALL_RULE"
gcloud compute firewall-rules delete "$FIREWALL_RULE" --quiet || echo "Skipping $FIREWALL_RULE, not found."

echo "Deleting SSL certificate: $SSL_CERTIFICATE"
gcloud compute ssl-certificates delete "$SSL_CERTIFICATE" --global --quiet || echo "Skipping $SSL_CERTIFICATE, not found."

echo "Deleting reserved static IP: $RESERVED_IP"
gcloud compute addresses delete "$RESERVED_IP" --global --quiet || echo "Skipping $RESERVED_IP, not found."

# 8) Storage
echo "Deleting storage bucket: $BUCKET_NAME"
gcloud storage buckets delete "gs://$BUCKET_NAME" --quiet || echo "Skipping bucket $BUCKET_NAME, not found."

# 9) Database
echo "Deleting Cloud SQL instance: $SQL_INSTANCE_NAME"
gcloud sql instances delete "$SQL_INSTANCE_NAME" --quiet || echo "Skipping Cloud SQL instance $SQL_INSTANCE_NAME, not found."

# 10) Tear down Private‑IP peering
echo "Deleting Private Service Connect peering"
gcloud services vpc-peerings delete \
  --service=servicenetworking.googleapis.com \
  --network="$NETWORK" \
  --quiet || echo "  > peering not found or already removed"

echo "Deleting reserved peering range"
gcloud compute addresses delete "google-managed-services-default" --global --quiet \
  || echo "  > reserved range not found, skipping"

echo "Resource destruction completed."
