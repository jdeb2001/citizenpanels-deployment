#!/bin/bash

# Project configuration settings
PROJECT_ID='ip1-deployment5'
PROJECT_NAME="Deployment CitizenPanel"
BILLING_ACCOUNT_ID="01D386-359298-8E53F3"
ORGANIZATION_ID="121645446631"
ZONE='europe-west1-b'
REGION='europe-west1'
CURRENT_ACCOUNT=$(gcloud config get-value account)

# Compute Engine Instance settings
VM_NAME='dotnet-vm'
MACHINE_TYPE='e2-medium'
IMAGE_TYPE='debian-12'
IMAGE_PROJECT='debian-cloud'
SQL_INSTANCE_NAME='dotnet-postgres'
INSTANCE_GROUP_NAME="instance-group"
INSTANCE_GROUP_ZONE="europe-west1-b"
INSTANCE_TEMPLATE_NAME="vm-instance"
INSTANCE_GROUP_SIZE=3
BASE_INSTANCE_NAME="dotnet-group"
TARGET_TAG='webserver'

# VPC peering config
NETWORK='default'
SERVICE="servicenetworking.googleapis.com"
RANGE_NAME="google-managed-services-default"
CIDR="10.10.0.0/16"

# Health Check Config
HEALTH_CHECK_NAME="lb-check"

# DB Config
DATABASE_NAME='BurgerPanels'
DB_TIER="db-f1-micro"
DB_VERSION=POSTGRES_16
DB_EDITION=ENTERPRISE
DB_USER_NAME="appuser"
DB_PASSWORD_SECRET="burgerpanel-db-password"
DB_AVAILABILITY_TYPE=REGIONAL

# HTTPS config
CERTIFICATE_NAME="citizenpanel-cert"
CERT_MAP_NAME="citizenpanel-map"
MAP_ENTRY_NAME="citizenpanel-entry"
APEX_MAP_ENTRY_NAME="citizenpanel-apex-entry"
ADDRESS="citizenpanel.site"
STORAGE_TYPE="SSD"
TARGET_HTTPS_PROXY="https-proxy"
HTTPS_FORWARDING_RULE_NAME="https-forwarding-rule"
HTTPS_PROXY_NAME="https-proxy"
BACKEND_SERVICE_NAME="backend-service"
HTTP_PROXY_NAME="http-proxy"
HTTP_FORWARDING_RULE_NAME="forwarding-rule"


# DNS config
DNS_NAME="citizenpanel.net"
DNS_AUTH_NAME="citizenpanel-auth"
ZONE_NAME="citizenpanel-net"
RECORD_BASE="citizenpanel.net"
RECORD_WILDCARD="*.citizenpanel.net"
DNS_ZONE_DESCRIPTION="Managed zone for $DNS_NAME"
TTL=300

# Timeout to wait for SQL Database IP address (still used?)
TIMEOUT=60

# Backend
# Load Balancer IP name 
LB_IP_NAME="lb-ip"

# URL Map
URL_MAP="url-map"

# Additional firewall rules (still necessary?)
HTTP_FIREWALL_RULE="allow-http"
HTTP_FIREWALL_RULE_DESCRIPTION="Allows HTTP traffic for the .NET web application."
FIREWALL_SOURCE_RANGE=35.191.0.0/16,130.211.0.0/22

# Autoscaling configuration
MAX_NUM_REPLICAS=3
TARGET_CPU_UTILIZATION=0.6

# Branch to pull
GIT_BRANCH="${GIT_BRANCH:-main}"

# Bucket configuration
BUCKET_LOCATION=EUROPE-WEST1
BUCKET_NAME="kdg-noname-11-bucket2"
SERVICE_ACCOUNT_NAME="bucket-service"
SERVICE_ACCOUNT_EMAIL="${SERVICE_ACCOUNT_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"

# Redis configuration
REDIS_INSTANCE_NAME="redis-instance"
REDIS_TIER=basic
REDIS_SIZE=1
REDIS_VERSION=redis_7_0
REDIS_CONNECT_MODE=PRIVATE_SERVICE_ACCESS
REDIS_DISPLAY_NAME="redis-instance"
REDIS_AUTH_SECRET="redis-auth-secret"

# Secret .env
DOTENV_SECRET_NAME="dotenv"