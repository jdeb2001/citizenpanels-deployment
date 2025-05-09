#!/bin/bash

# load PROJECT_ID, ZONE, INSTANCE_GROUP_NAME, etc.
source ./config.sh

sanitize_branch() {
    echo "$1" \
    | tr '[:upper:]' '[:lower:]' \
    | sed 's#[/_]\+#-#g' \
    | sed 's/[^a-z0-9-]//g' \
    | sed -e 's/^-*//' -e 's/-*$//'
}

if [ -z "$1" ]; then 
    echo "Usage: $0 <git-branch>"
    exit 1
fi

get_db_password() {
    echo "Getting DB password from Secret Manager..."
    DB_PASSWORD=$(gcloud secrets versions access latest --secret="burgerpanel-db-password")
}

# DB_PASSWORD=$(gcloud secrets versions access latest --secret="burgerpanel-db-password")

get_cloud_sql_ip() {
    echo "Retrieving Cloud SQL private IP for $SQL_INSTANCE_NAME..."

    SQL_IP=$(gcloud sql instances describe $SQL_INSTANCE_NAME \
           --format='value(ipAddresses[2].ipAddress)')
    echo "SQL IP: $SQL_IP"
}

create_new_instance_template_for_branch() {
    echo "Creating new instance template $NEW_TEMPLATE (branch=$RAW_BRANCH)..."
    gcloud compute instance-templates create "$NEW_TEMPLATE" \
        --machine-type="$MACHINE_TYPE" \
        --image-family="$IMAGE_TYPE" \
        --image-project="$IMAGE_PROJECT" \
        --metadata-from-file startup-script=startup.sh \
        --metadata git-branch="${RAW_BRANCH}",deploy-user="${DEPLOY_USER}",deploy-token="${DEPLOY_TOKEN}",sql-ip="${SQL_IP}",sql-password="${DB_PASSWORD}",resend-token="${RESEND_TOKEN}",gemini-token="${GEMINI_TOKEN}" \
        --tags="$TARGET_TAG"
}

point_instance_group_to_template() {
    echo "Pointing Instance Group $INSTANCE_GROUP_NAME to template $NEW_TEMPLATE..."
    gcloud compute instance-groups managed set-instance-template "$INSTANCE_GROUP_NAME" \
        --zone="$ZONE" \
        --template="$NEW_TEMPLATE"
}

rolling_restart() {
    echo "Starting rolling restart of MIG '$INSTANCE_GROUP_NAME' in zone '$ZONE'…"

    gcloud compute instance-groups managed rolling-action restart "$INSTANCE_GROUP_NAME" \
        --zone="$ZONE" \

    echo "Rolling restart kicked off with new branch $RAW_BRANCH. Each VM will reboot (running startup.sh) and pull the latest 'main'. It can take a few minutes for the application to become fully functional again."
}

RAW_BRANCH="$1"
SAFE_BRANCH=$(sanitize_branch "$RAW_BRANCH")
NEW_TEMPLATE="${INSTANCE_TEMPLATE_NAME}-${SAFE_BRANCH}"

get_db_password
get_cloud_sql_ip
create_new_instance_template_for_branch
point_instance_group_to_template
rolling_restart