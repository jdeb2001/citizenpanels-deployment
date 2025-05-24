#!/bin/bash
# Maakt health check aan voor onze VMs
create_health_check() {
    echo "Health check: $HEALTH_CHECK_NAME"

    if gcloud compute health-checks describe "$HEALTH_CHECK_NAME" \
        --format="value(name)" &>/dev/null; then
        echo "Health check $HEALTH_CHECK_NAME already exists, skipping"
    else
    gcloud compute health-checks create http $HEALTH_CHECK_NAME \
        --request-path="/" \
        --port=$HEALTH_CHECK_PORT || handle_error "Failed to create health check"
    fi
}

# Named port
set_named_port() {
    echo "Configuring named ports on $INSTANCE_GROUP_NAME..."
    current=$(gcloud compute instance-groups managed describe "$INSTANCE_GROUP_NAME" \
    --region="$REGION" \
    --format="value(namedPorts)" 2>/dev/null || echo "")
  if grep -q "http:[[:space:]]*80" <<<"$current"; then
    echo "Named port http:80 already set; skipping."
  else
    echo "Setting named port http:80 on '$INSTANCE_GROUP_NAME'…"
    gcloud compute instance-groups managed set-named-ports "$INSTANCE_GROUP_NAME" \
      --named-ports=http:80 \
      --region="$REGION" \
    || handle_error "Failed to set named ports"
  fi
}

# Backend service
create_backend() {
    # backend in deze betekenis = de service die ervoor gaat zorgen hoe inkomend verkeer gerouteert zal worden naar de verschillende VM instances die we opstarten
    echo "Backend service $BACKEND_SERVICE_NAME"

    if gcloud compute backend-services describe "$BACKEND_SERVICE_NAME" \
        --global --format="value(name)" &>/dev/null; then
    echo "Backend service $BACKEND_SERVICE_NAME already exists, skipping creation"
    else
        echo "Creating backend service $BACKEND_SERVICE_NAME"
        gcloud compute backend-services create $BACKEND_SERVICE_NAME \
            --protocol=HTTP \
            --health-checks="$HEALTH_CHECK_NAME"\
            --port-name=http \
            --global || handle_error "Failed to create backend service."
    fi

    echo "Adding instance group $INSTANCE_GROUP_NAME to backend service $BACKEND_SERVICE_NAME..."
    gcloud compute backend-services add-backend $BACKEND_SERVICE_NAME \
        --instance-group="$INSTANCE_GROUP_NAME" \
        --instance-group-region="$REGION" \
        --global || echo "Failed to add"


    echo "URL map: $URL_MAP"
    if gcloud compute url-maps describe "$URL_MAP" --format="value(name)" &>/dev/null; then
        echo "URL map $URL_MAP exists, skipping."
    else
        echo "Creating URL map $URL_MAP..."
        gcloud compute url-maps create $URL_MAP \
        --default-service=$BACKEND_SERVICE_NAME \
        || handle_error "Failed to create URL map."
    fi
}

# HTTP Proxy
create_http_proxy() {
    echo "HTTP Proxy: $HTTP_PROXY_NAME"
  if gcloud compute target-http-proxies describe "$HTTP_PROXY_NAME" \
       --format="value(name)" &>/dev/null; then
    echo "HTTP proxy '$HTTP_PROXY_NAME' exists; skipping."
  else
    echo "Creating HTTP proxy '$HTTP_PROXY_NAME'…"
    gcloud compute target-http-proxies create "$HTTP_PROXY_NAME" \
      --url-map="$URL_MAP" \
    || handle_error "Failed to create HTTP proxy"
  fi
}

# HTTP forwarding rule
configure_http_forwarding_rule() {
    echo "Forwarding Rule: $HTTP_FORWARDING_RULE_NAME"
    if gcloud compute forwarding-rules describe "$HTTP_FORWARDING_RULE_NAME" \
       --global --format="value(name)" &>/dev/null; then
    echo "HTTP forwarding rule '$HTTP_FORWARDING_RULE_NAME' exists; skipping."
  else
    echo "Creating HTTP forwarding rule '$HTTP_FORWARDING_RULE_NAME'…"
    gcloud compute forwarding-rules create "$HTTP_FORWARDING_RULE_NAME" \
      --global \
      --address="$LB_IP_NAME" \
      --target-http-proxy="$HTTP_PROXY_NAME" \
      --ports=80 \
    || handle_error "Failed to create HTTP forwarding rule"
  fi
}

# HTTPS proxy
create_https_proxy() {
    echo "HTTPS proxy: $HTTPS_PROXY_NAME"
     if gcloud compute target-https-proxies describe "$HTTPS_PROXY_NAME" \
       --format="value(name)" &>/dev/null; then
    echo "HTTPS proxy '$HTTPS_PROXY_NAME' exists; skipping."
  else
    echo "Creating HTTPS proxy '$HTTPS_PROXY_NAME'…"
    gcloud compute target-https-proxies create "$HTTPS_PROXY_NAME" \
      --url-map="$URL_MAP" \
      --certificate-map="$CERT_MAP_NAME" \
      --global \
    || handle_error "Failed to create HTTPS proxy"
  fi
}

# HTTPS forwarding rule
configure_https_forwarding_rule() {
    echo "Creating HTTPS forwarding rule..."
    if gcloud compute forwarding-rules describe "$HTTPS_FORWARDING_RULE_NAME" \
       --global --format="value(name)" &>/dev/null; then
    echo "HTTPS forwarding rule '$HTTPS_FORWARDING_RULE_NAME' exists; skipping."
  else
    echo "Creating HTTPS forwarding rule '$HTTPS_FORWARDING_RULE_NAME'…"
    gcloud compute forwarding-rules create "$HTTPS_FORWARDING_RULE_NAME" \
      --global \
      --address="$LB_IP_NAME" \
      --target-https-proxy="$HTTPS_PROXY_NAME" \
      --ports=443 \
    || handle_error "Failed to create HTTPS forwarding rule"
    fi

    LB_IP=$(gcloud compute forwarding-rules describe "$HTTPS_FORWARDING_RULE_NAME" \
         --global --format="value(IPAddress)")
    echo "Your public Load‑Balancer IP is: $LB_IP"

}