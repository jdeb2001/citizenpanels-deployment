#!/bin/bash

for cmd in gcloud jq; do
  command -v $cmd >/dev/null 2>&1 || { 
    echo "Required command '$cmd' not found in PATH"; exit 1; 
  }
done


# load PROJECT_ID, ZONE, INSTANCE_GROUP_NAME, etc.
source ./config.sh
source ./.env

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
           --format='value(ipAddresses[1].ipAddress)')
    echo "SQL IP: $SQL_IP"
}

get_redis_info() {
    echo "Retrieving Redis info..."
    REDIS_HOST=$(gcloud redis instances describe "$REDIS_INSTANCE_NAME" \
        --region="$REGION" \
        --format="value(host)")
    REDIS_PORT=$(gcloud redis instances describe "$REDIS_INSTANCE_NAME" \
        --region="$REGION" \
        --format='value(port)')
    REDIS_AUTH=$(gcloud redis instances get-auth-string "$REDIS_INSTANCE_NAME" \
        --region="$REGION" \
        --format="value(authString)")
    
    echo "Redis info: $REDIS_HOST:$REDIS_PORT with auth: $REDIS_AUTH"
}

create_new_instance_template_for_branch() {
    echo "Creating new instance template $NEW_TEMPLATE (branch=$RAW_BRANCH)..."
    gcloud compute instance-templates create "$NEW_TEMPLATE" \
        --machine-type="$MACHINE_TYPE" \
        --image-family="$IMAGE_TYPE" \
        --image-project="$IMAGE_PROJECT" \
        --service-account="$SERVICE_ACCOUNT_EMAIL" \
        --metadata-from-file startup-script=startup.sh \
        --metadata git-branch="${RAW_BRANCH}",deploy-user="${GITLAB_DEPLOY_USER}",deploy-token="${GITLAB_DEPLOY_TOKEN}",sql-ip="${SQL_IP}",sql-password="${DB_PASSWORD}",resend-token="${RESEND_TOKEN}",gemini-token="${GEMINI_TOKEN}",gemeente-api="${GEMEENTE_API}",redis-host="${REDIS_HOST}",redis-port="${REDIS_PORT}",redis-auth="${REDIS_AUTH}",deelgemeente-api="${DEELGEMEENTE_API}"\
        --tags="$TARGET_TAG"
}

point_instance_group_to_template() {
    echo "Pointing Instance Group $INSTANCE_GROUP_NAME to template $NEW_TEMPLATE..."
    gcloud compute instance-groups managed set-instance-template "$INSTANCE_GROUP_NAME" \
        --region="$REGION" \
        --template="$NEW_TEMPLATE"
}

rolling_restart() {
    echo "Starting rolling restart of MIG '$INSTANCE_GROUP_NAME' in region '$REGION'…"

    gcloud compute instance-groups managed rolling-action start-update "$INSTANCE_GROUP_NAME" \
        --region="$REGION" \
        --version template="$NEW_TEMPLATE" \
        --max-surge=3 \
        --max-unavailable=0

    echo "Rolling restart kicked off with new branch $RAW_BRANCH. Each VM will reboot (running startup.sh) and pull the latest commit on the specified branch. It can take a few minutes for the application to become fully functional again."
}

RAW_BRANCH="$1"
SAFE_BRANCH=$(sanitize_branch "$RAW_BRANCH")
NEW_TEMPLATE="${INSTANCE_TEMPLATE_NAME}-${SAFE_BRANCH}"

get_db_password
get_cloud_sql_ip
get_redis_info
create_new_instance_template_for_branch
point_instance_group_to_template
rolling_restart