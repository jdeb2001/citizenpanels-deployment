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
NETWORK='default'

# retrieve deploy token secrets from secret manager
DEPLOY_USER=$(gcloud secrets versions access latest --secret="GITLAB_DEPLOY_USER")
DEPLOY_TOKEN=$(gcloud secrets versions access latest --secret="GITLAB_DEPLOY_TOKEN")

# Health Check Config
HEALTH_CHECK_NAME="lb-check"

# DB Config
DATABASE_NAME='BurgerPanels'
DB_TIER="db-f1-micro"
CERTIFICATE_NAME="noname-ssl-certificate"
ADDRESS="citizenpanel.site"
STORAGE_TYPE="SSD"
DB_PASSWORD="S3cureP@ssw0rd"

INSTANCE_GROUP_NAME="instance-group"

# Storage config
BUCKET_NAME="kdg-noname-11-bucket"
MEMBER="jules.debbaut@student.kdg.be"