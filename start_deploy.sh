#!/bin/bash
# TODO: configuratie afsplitsen naar aparte config.sh file
PROJECT_ID=$(gcloud config get-value project)
ZONE='europe-west1-b'
REGION='europe-west1'
VM_NAME='dotnet-vm'
MACHINE_TYPE='e2-micro'
IMAGE_TYPE='debian-12'
IMAGE_PROJECT='debian-cloud'
SQL_INSTANCE_NAME='dotnet-postgres'

# retrieve deploy token secrets from secret manager
DEPLOY_USER=$(gcloud secrets versions access latest --secret="GITLAB_DEPLOY_USER")
DEPLOY_TOKEN=$(gcloud secrets versions access latest --secret="GITLAB_DEPLOY_TOKEN")

# Health Check Config
HEALTH_CHECK_NAME="lb-check"

# DB Config
DATABASE_NAME='BurgerPanels'
DB_TIER="db-f1-micro"
STORAGE_TYPE="SSD"

# Storage config
BUCKET_NAME="noname-bucket"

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

install_google_cloud() {
    if ! which gcloud > /dev/null
    then
        echo "Google Cloud CLI not found. Installing now."
        curl -O https://dl.google.com/dl/cloudsdk/channels/rapid/downloads/google-cloud-cli-linux-x86_64.tar.gz
        tar -xf google-cloud-cli-linux-x86_64.tar.gz
        ./google-cloud-sdk/install.sh
        gcloud auth login
        rm -f google-cloud-cli-linux-x86_64.tar.gz
        echo "Google Cloud CLI installation complete."
    else
        echo "Google Cloud CLI already installed. Skipping this step."
    fi
}

enable_apis() {
    gcloud services enable sqladmin.googleapis.com
	gcloud services enable compute.googleapis.com
	gcloud services enable dns.googleapis.com
	gcloud services enable cloudresourcemanager.googleapis.com
	gcloud services enable storage-api.googleapis.com
	gcloud services enable storage-component.googleapis.com
	gcloud services enable iam.googleapis.com
	gcloud services enable redis.googleapis.com
	gcloud services enable secretmanager.googleapis.com
}



create_vms() {
    echo "Creating Compute Instance VM and linking startup.sh..."
    gcloud compute instances create "$VM_NAME" \
    --zone "$ZONE" \
    --machine-type "$MACHINE_TYPE" \
    --image-family "$IMAGE_TYPE" \
    --image-project "$IMAGE_PROJECT" \
    --tags http-server,https-server \
    --metadata-from-file startup-script=startup.sh \
    --metadata deploy-user="${DEPLOY_USER}",deploy-token="${DEPLOY_TOKEN}" \
    --service-account gitlab-9a4fa16202962446e8f965@ip1-deployment-451218.iam.gserviceaccount.com
    
    gcloud compute firewall-rules create allow-http-https \
    --allow tcp:80,tcp:443 \
    --target-tags http-server,https-server \
    --direction INGRESS \
    --priority 1000 \
    --quiet
}

create_instance_template() {
    echo "Creating VM instance template for Managed Instance Group..."
    gcloud compute instance-templates create vm-instance \
        --machine-type=e2-micro \
        --image-family=debian-12 \
        --image-project=debian-cloud \
        --metadata-from-file startup-script=startup.sh \
        --metadata deploy-user="${DEPLOY_USER},deploy-token=${DEPLOY_TOKEN}" \
        --tags=webserver
}

create_managed_instance_group() {
    echo "Creating managed instance group."
    gcloud compute instance-groups managed create group \
        --base-instance-name=dotnet-group \
        --size=3 \
        --template=vm-instance \
        --zone=europe-west1-b
    echo "Configuring autoscaling..."
    gcloud compute instance-groups managed set-autoscaling group \
        --zone=europe-west1-b \
        --max-num-replicas=5 \
        --target-cpu-utilization=0.6
}

create_bucket() {
    if gcloud storage buckets list --project=$PROJECT_ID | grep -q $BUCKET_NAME; then
        echo "Bucket $BUCKET_NAME already exists. Skipping..."
    else
        echo "Creating bucket..."
        gcloud storage buckets create gs://$BUCKET_NAME \
            --project=$PROJECT_ID
    fi

    # moet er hier nog iets anders gedaan worden voorlopig?
}


create_health_check() {
    echo "Creating health check for VMs"
    gcloud compute health-checks create http lb-health-check \
        --request-path="/" \
        --port=5000
    gcloud compute instance-groups managed set-named-ports group \
        --named-ports=http:5000 \
        --zone=europe-west1-b
        # TODO: check dat deze poort zeker klopt
}

create_backend() {
    # backend in deze betekenis = de service die ervoor gaat zorgen hoe inkomend verkeer gerouteert zal worden naar de verschillende VM instances die we opstarten
    echo "Creating backend service"
    gcloud compute backend-services create backend-service \
        --protocol=HTTP \
        --health-checks=lb-health-check \
        --port-name=http \
        --global

    gcloud compute backend-services add-backend backend-service \
        --instance-group=group \
        --instance-group-zone=europe-west1-b \
        --global

    gcloud compute url-maps create url-map \
        --default-service=backend-service
}

create_http_proxy() {
    echo "Creating HTTP proxy..."
    gcloud compute target-http-proxies create http-proxy \
        --url-map=url-map

    gcloud compute forwarding-rules create forwarding-rule \
        --global \
        --target-http-proxy=http-proxy \
        --ports=80

    # TODO: forwarding rules verder uitwerken
}


create_database() {
    echo "Creating Cloud SQL Postgres instance."
    gcloud sql instances create "$SQL_INSTANCE_NAME" \
    --database-version=POSTGRES_16 \
    --region "$REGION" \
    --tier="$DB_TIER" \
    --project="$PROJECT_ID" \
    --edition=ENTERPRISE

    SQL_IP=$(gcloud sql instances describe "$SQL_INSTANCE_NAME" --format="value(ipAddresses[0].ipAddress)")
    echo "Cloud SQL IP: $SQL_IP"

    echo "Creating database in instance $SQL_INSTANCE_NAME..."
    gcloud sql databases create "$DATABASE_NAME" --instance="$SQL_INSTANCE_NAME"
}
#TODO: Google Cloud VM en SQL instance op private network zettSen

# gcloud sql instances patch "$SQL_INSTANCE_NAME" --authorized-networks=<SUBNET>
echo "Starting deployment..."
install_google_cloud
create_database
create_instance_template
create_managed_instance_group
create_health_check
create_backend
create_http_proxy

# voor standalone VM testing:
# create_vms

echo "Deployment voltooid!"
