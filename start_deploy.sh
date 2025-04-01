#!/bin/bash

PROJECT_ID=$(gcloud config get-value project)µ
# kijk na dat deze zone klopt
ZONE='europe-west1-b'
REGION='europe-west1-b'
VM_NAME='dotnet-vm'
MACHINE_TYPE='e2-micro'
IMAGE_TYPE='debian-12'
IMAGE_PROJECT='debian-cloud'
SQL_INSTANCE_NAME='dotnet-postgres'
DATABASE_NAME='BurgerPanels'

install_google_cloud() {
    if ! command -v gcloud init 2>&1 >/dev/null
    then
        echo "Google Cloud SDK not found. Installing now."
    fi
}

startup

echo "Starting deployment..."

create_vms() {
    gcloud compute instances create "$VM_NAME" \
    --zone "$ZONE" \
    --machine-type "$MACHINE_TYPE" \
    --image-family "$IMAGE_FAMILY" \
    --tags http-server,https-server \
    --metadata-from-file startup-script=startup.sh
    
    gcloud compute firewall-rules create allow-http-https \
    --allow tcp:80,tcp:443 \
    --target-tags http-server,https-server \
    --direction INGRESS \
    --priority 1000 \
    --quiet
}

create_database() {
    echo "Creating Cloud SQL Postgres instance."
    gcloud sql instances create "$SQL_INSTANCE_NAME" \
    --database-version=POSTGRES_16 \
    --region "$REGION"
}

# gcloud sql instances patch "$SQL_INSTANCE_NAME" --authorized-networks=<SUBNET>

install_google_cloud
create_vms
create_database

