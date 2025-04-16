#!/bin/bash
set -e

# Define resource names (must match your deploy script)
PROJECT_ID=$(gcloud config get-value project)
ZONE='europe-west1-b'
REGION='europe-west1'
VM_NAME='dotnet-vm'
INSTANCE_TEMPLATE='vm-instance'
INSTANCE_GROUP_NAME='instance-group'
FORWARDING_RULE='forwarding-rule'
HTTP_PROXY='http-proxy'
URL_MAP='url-map'
BACKEND_SERVICE='backend-service'
SSL_CERTIFICATE='noname-ssl-certificate'
HEALTH_CHECK='lb-health-check'
FIREWALL_RULE='allow-http-https'
BUCKET_NAME="kdg-noname-11-bucket"
SQL_INSTANCE_NAME='dotnet-postgres'
DATABASE_NAME='BurgerPanels'

echo "Starting destruction of resources..."

# 1. Delete forwarding rule (global)
echo "Deleting forwarding rule: $FORWARDING_RULE"
gcloud compute forwarding-rules delete "$FORWARDING_RULE" --global --quiet || echo "Skipping $FORWARDING_RULE, not found."

# 2. Delete target HTTP proxy
echo "Deleting HTTP proxy: $HTTP_PROXY"
gcloud compute target-http-proxies delete "$HTTP_PROXY" --quiet || echo "Skipping $HTTP_PROXY, not found."

# 3. Delete URL map
echo "Deleting URL map: $URL_MAP"
gcloud compute url-maps delete "$URL_MAP" --quiet || echo "Skipping $URL_MAP, not found."

# 4. Delete backend service (global)
echo "Deleting backend service: $BACKEND_SERVICE"
gcloud compute backend-services delete "$BACKEND_SERVICE" --global --quiet || echo "Skipping $BACKEND_SERVICE, not found."

# 5. Delete SSL certificate (global)
echo "Deleting SSL certificate: $SSL_CERTIFICATE"
gcloud compute ssl-certificates delete "$SSL_CERTIFICATE" --global --quiet || echo "Skipping SSL certificate $SSL_CERTIFICATE, not found."

# 6. Delete health check
echo "Deleting health check: $HEALTH_CHECK"
gcloud compute health-checks delete "$HEALTH_CHECK" --quiet || echo "Skipping $HEALTH_CHECK, not found."

# 7. Delete managed instance group
echo "Deleting managed instance group: $INSTANCE_GROUP_NAME"
gcloud compute instance-groups managed delete "$INSTANCE_GROUP_NAME" --zone "$ZONE" --quiet || echo "Skipping managed instance group $INSTANCE_GROUP_NAME, not found."

# 8. Delete instance template
echo "Deleting instance template: $INSTANCE_TEMPLATE"
gcloud compute instance-templates delete "$INSTANCE_TEMPLATE" --quiet || echo "Skipping instance template $INSTANCE_TEMPLATE, not found."

# 9. Delete firewall rule
echo "Deleting firewall rule: $FIREWALL_RULE"
gcloud compute firewall-rules delete "$FIREWALL_RULE" --quiet || echo "Skipping firewall rule $FIREWALL_RULE, not found."

# 10. Delete storage bucket
echo "Deleting storage bucket: $BUCKET_NAME"
gcloud storage buckets delete "gs://$BUCKET_NAME" --quiet || echo "Skipping bucket $BUCKET_NAME, not found."

# 11. Optionally, delete the standalone VM if it exists
# echo "Deleting standalone VM: $VM_NAME"
# gcloud compute instances delete "$VM_NAME" --zone "$ZONE" --quiet || echo "Skipping VM $VM_NAME, not found."

# 12. Delete Cloud SQL instance (deletes the database as well)
echo "Deleting Cloud SQL instance: $SQL_INSTANCE_NAME"
gcloud sql instances delete "$SQL_INSTANCE_NAME" --quiet || echo "Skipping Cloud SQL instance $SQL_INSTANCE_NAME, not found."

echo "Resource destruction completed."
