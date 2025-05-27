#!/bin/bash
# Instance template aanmaken: deze template zal gebruikt worden door de autoscaler om bijvoorbeeld exacte nieuwe instantie van de gewenste VM hier op te starten.
create_instance_template() {
    echo "Instance template: $INSTANCE_TEMPLATE_NAME"
    if gcloud compute instance-templates describe "$INSTANCE_TEMPLATE_NAME" \
        --format="value(name)" &>/dev/null; then
        echo "Instance template $INSTANCE_TEMPLATE_NAME already exists, skipping"
    else
        echo "Creating instance template $INSTANCE_TEMPLATE_NAME"
        gcloud compute instance-templates create "$INSTANCE_TEMPLATE_NAME" \
            --machine-type=$MACHINE_TYPE \
            --image-family=$IMAGE_TYPE \
            --image-project=$IMAGE_PROJECT \
            --scopes=https://www.googleapis.com/auth/cloud-platform \
            --service-account="$SERVICE_ACCOUNT_EMAIL" \
            --metadata-from-file startup-script=startup.sh \
            --metadata git-branch="${GIT_BRANCH}",deploy-user="${GITLAB_DEPLOY_USER}",deploy-token="${GITLAB_DEPLOY_TOKEN}",sql-ip="${SQL_IP}",sql-password="${DB_PASSWORD}",resend-token="${RESEND_TOKEN}",gemini-token="${GEMINI_TOKEN}",gemeente-api="${GEMEENTE_API}",redis-host="${REDIS_HOST}",redis-port="${REDIS_PORT}",redis-auth="${REDIS_AUTH}",deelgemeente-api="${DEELGEMEENTE_API}" \
            --tags=$TARGET_TAG || handle_error "Failed to create instance template."
    fi
}

# Hier maken we dan de instance group aan die voortvloeit uit onze instance template
create_managed_instance_group() {
    echo "Managed Instance Group: $INSTANCE_GROUP_NAME"
    if gcloud compute instance-groups managed describe $INSTANCE_GROUP_NAME \
        --region="$REGION" --format="value(name)" &>/dev/null; then
        echo "Instance group $INSTANCE_GROUP_NAME already exists, skipping"
    else
        echo "Creating instance group $INSTANCE_GROUP_NAME"
        gcloud compute instance-groups managed create "$INSTANCE_GROUP_NAME" \
            --base-instance-name="$BASE_INSTANCE_NAME" \
            --size=$INSTANCE_GROUP_SIZE \
            --template="$INSTANCE_TEMPLATE_NAME" \
            --region="$REGION" || handle_error "Failed to create instance group"
    fi
}

# Autoscaling wordt dan op deze instance group ook geconfigureerd
# Dit is het principe dat ervoor zal zorgen dat er enkel zo veel virtuele machines draaiende zijn als er maar nodig zijn
# MAX_NUM_REPLICAS = het maximum aantal virtuele machines dat er tegelijkertijd kunnen draaien
configure_autoscaling() {
    echo "Autoscaling for $INSTANCE_GROUP_NAME"
    
    if ! gcloud compute instance-groups managed describe "$INSTANCE_GROUP_NAME" \
        --region="$REGION" --format="value(name)" &>/dev/null; then
        handle_error "Instance group $INSTANCE_GROUP_NAME not found, can't configure autoscaling."
    fi

    echo "Setting autoscaling on $INSTANCE_GROUP_NAME"
    gcloud compute instance-groups managed set-autoscaling $INSTANCE_GROUP_NAME \
        --region=$REGION \
        --max-num-replicas=$MAX_NUM_REPLICAS \
        --target-cpu-utilization=$TARGET_CPU_UTILIZATION || handle_error "Failed to configure autoscaling on $INSTANCE_GROUP_NAME"
}

