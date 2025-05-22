#!/bin/bash
create_health_check() {
    echo "Creating health check for VMs"
    gcloud compute health-checks create http $HEALTH_CHECK_NAME \
        --request-path="/" \
        --port=$HEALTH_CHECK_PORT || echo "Failed to create health check"
}

set_named_port() {
    echo "Configuring ports..."
    gcloud compute instance-groups managed set-named-ports $INSTANCE_GROUP_NAME \
        --named-ports=http:80 \
        --region="$REGION" || echo "Failed to set named ports"
}

create_backend() {
    # backend in deze betekenis = de service die ervoor gaat zorgen hoe inkomend verkeer gerouteert zal worden naar de verschillende VM instances die we opstarten
    echo "Creating backend service"
    gcloud compute backend-services create $BACKEND_SERVICE_NAME \
        --protocol=HTTP \
        --health-checks="$HEALTH_CHECK_NAME"\
        --port-name=http \
        --global || echo "Skipping"

    gcloud compute backend-services add-backend $BACKEND_SERVICE_NAME \
        --instance-group="$INSTANCE_GROUP_NAME" \
        --instance-group-region="$REGION" \
        --global

    gcloud compute url-maps create $URL_MAP \
        --default-service=$BACKEND_SERVICE_NAME
}

create_http_proxy() {
    echo "Creating HTTP proxy..."
    gcloud compute target-http-proxies create "$HTTP_PROXY_NAME" \
        --url-map="$URL_MAP"
}

configure_http_forwarding_rule() {
    echo "Creating HTTP forwarding rule..."
    gcloud compute forwarding-rules create $HTTP_FORWARDING_RULE_NAME \
        --global \
        --address=$LB_IP_NAME \
        --target-http-proxy=$HTTP_PROXY_NAME \
        --ports=80
}

create_https_proxy() {
    echo "Creating HTTPS proxy..."
    gcloud compute target-https-proxies create $HTTPS_PROXY_NAME \
        --url-map="$URL_MAP" \
        --certificate-map="$CERT_MAP_NAME" \
        --global 
        #|| handle_error "Failed to create HTTPS proxy"
}

configure_https_forwarding_rule() {
    echo "Creating HTTPS forwarding rule..."
    gcloud compute forwarding-rules create $HTTPS_FORWARDING_RULE_NAME \
     --global \
     --address="$LB_IP_NAME" \
     --target-https-proxy="$TARGET_HTTPS_PROXY" \
     --ports=443

     LB_IP=$(gcloud compute forwarding-rules describe $HTTPS_FORWARDING_RULE_NAME \
         --global --format="value(IPAddress)")
    echo "Your public Load‑Balancer IP is: $LB_IP"

}