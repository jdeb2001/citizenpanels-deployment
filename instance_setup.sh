#!/bin/bash
create_instance_template() {
    echo "Creating VM instance template for Managed Instance Group..."
    gcloud compute instance-templates create "$INSTANCE_TEMPLATE_NAME" \
        --machine-type=$MACHINE_TYPE \
        --image-family=$IMAGE_TYPE \
        --image-project=$IMAGE_PROJECT \
        --scopes=https://www.googleapis.com/auth/cloud-platform \
        --service-account="$SERVICE_ACCOUNT_EMAIL" \
        --metadata-from-file startup-script=startup.sh \
        --metadata git-branch="${GIT_BRANCH}",deploy-user="${GITLAB_DEPLOY_USER}",deploy-token="${GITLAB_DEPLOY_TOKEN}",sql-ip="${SQL_IP}",sql-password="${DB_PASSWORD}",resend-token="${RESEND_TOKEN}",gemini-token="${GEMINI_TOKEN}",gemeente-api="${GEMEENTE_API}",redis-host="${REDIS_HOST}",redis-port="${REDIS_PORT}",redis-auth="${REDIS_AUTH}",deelgemeente-api="${DEELGEMEENTE_API}" \
        --tags=$TARGET_TAG || echo "Error during creation of instance template, attempting to skip and continue"
        #|| handle_error "Failed to create instance template."
}

create_managed_instance_group() {
    echo "Creating managed instance group."
    gcloud compute instance-groups managed create "$INSTANCE_GROUP_NAME" \
        --base-instance-name="$BASE_INSTANCE_NAME" \
        --size=$INSTANCE_GROUP_SIZE \
        --template="$INSTANCE_TEMPLATE_NAME" \
        --region="$REGION" || echo "Failed to create instance group"
}

configure_autoscaling() {
    echo "Configuring autoscaling..."
    gcloud compute instance-groups managed set-autoscaling $INSTANCE_GROUP_NAME \
        --region=$REGION \
        --max-num-replicas=$MAX_NUM_REPLICAS \
        --target-cpu-utilization=$TARGET_CPU_UTILIZATION || echo "Failed to create autoscaling"
}

