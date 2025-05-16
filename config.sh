#!/bin/bash
# TODO: configuratie afsplitsen naar aparte config.sh file
PROJECT_ID=$(gcloud config get-value project)
ZONE='europe-west1-b'
REGION='europe-west1'
VM_NAME='dotnet-vm'
MACHINE_TYPE='e2-medium'
IMAGE_TYPE='debian-12'
IMAGE_PROJECT='debian-cloud'
SQL_INSTANCE_NAME='dotnet-postgres'
CURRENT_ACCOUNT=$(gcloud config get-value account)

# VPC peering config
NETWORK='default'
SERVICE="servicenetworking.googleapis.com"
RANGE_NAME="google-managed-services-default"
CIDR="10.10.0.0/16"

# retrieve deploy token secrets from secret manager
DEPLOY_USER=$(gcloud secrets versions access latest --secret="GITLAB_DEPLOY_USER")
DEPLOY_TOKEN=$(gcloud secrets versions access latest --secret="GITLAB_DEPLOY_TOKEN")
RESEND_TOKEN=$(gcloud secrets versions access latest --secret="RESEND_TOKEN")
CLOUDFLARE_TOKEN=$(gcloud secrets versions access latest --secret="CLOUDFLARE_TOKEN")
GEMINI_TOKEN="$(gcloud secrets versions access latest --secret="GEMINI_TOKEN")"
CLOUDFLARE_ZONE_ID="c28f8d728b16108415edf9f9115fa9b7"
GEMEENTE_API=$(gcloud secrets versions access latest --secret="GEMEENTE_API")

# Health Check Config
HEALTH_CHECK_NAME="lb-check"

# DB Config
DATABASE_NAME='BurgerPanels'
DB_TIER="db-f1-micro"
DB_VERSION=POSTGRES_16
DB_EDITION=ENTERPRISE
DB_PASSWORD_SECRET="burgerpanel-db-password"

# HTTPS config
CERTIFICATE_NAME="wildcard-cert"
ADDRESS="citizenpanel.site"
STORAGE_TYPE="SSD"
TARGET_TAG='webserver'

INSTANCE_GROUP_NAME="instance-group"
INSTANCE_GROUP_ZONE="europe-west1-b"
INSTANCE_TEMPLATE_NAME="vm-instance"
INSTANCE_GROUP_SIZE=3
BASE_INSTANCE_NAME="dotnet-group"

# Storage config
BUCKET_NAME="kdg-noname-11-bucket"

# DNS config
DNS_NAME="citizenpanel.net"
DNS_AUTH_NAME="citizenpanel-auth"
ZONE_NAME="citizenpanel-net"
RECORD_BASE="citizenpanel.net"
RECORD_WILDCARD="*.citizenpanel.net"
DNS_ZONE_DESCRIPTION="Managed zone for $DNS_NAME"
RECORD_SET="citizenpanel.site."
TTL=300

TIMEOUT=60

# Load Balancer IP
LB_IP_NAME="lb-ip"

CERT_MAP_NAME="citizenpanel-map"
MAP_ENTRY_NAME="citizenpanel-entry"

URL_MAP="url-map"

TARGET_HTTPS_PROXY="https-proxy"
HTTPS_FORWARDING_RULE_NAME="https-forwarding-rule"
HTTPS_PROXY_NAME="https-proxy"
BACKEND_SERVICE_NAME="backend-service"
HTTP_PROXY_NAME="http-proxy"
HTTP_FORWARDING_RULE_NAME="forwarding-rule"

HTTP_FIREWALL_RULE="allow-http"
HTTP_FIREWALL_RULE_DESCRIPTION="Allows HTTP traffic for the .NET web application."
HTTPS_FIREWALL_RULE="allow-https"
HTTPS_FIREWALL_RULE_DESCRIPTION="Allows HTTPS traffic for the .NET web application."
HEALTH_CHECK_RULE="allow-health-check"
HEALTH_CHECK_PORT=80

# Autoscaling configuration
MAX_NUM_REPLICAS=3
TARGET_CPU_UTILIZATION=0.6

# Branch to pull
GIT_BRANCH="${GIT_BRANCH:-main}"

# Bucket configuration
BUCKET_LOCATION=EUROPE-WEST1

# Redis configuration
REDIS_INSTANCE_NAME="redis-instance"
REDIS_TIER=basic
REDIS_SIZE=1
REDIS_REGION=europe-west1
REDIS_VERSION=redis_7_0
REDIS_CONNECT_MODE=DIRECT_PEERING
REDIS_DISPLAY_NAME="redis-instance"