#!/bin/bash
configure_http_https_firewall_rule() {
    echo "Creating HTTP/HTTPS firewall rule..."
    gcloud compute firewall-rules create "$HTTP_FIREWALL_RULE" \
    --network=default \
    --allow tcp:80 \
    --target-tags $TARGET_TAG \
    --direction INGRESS \
    --priority 1000 \
    --description="${HTTP_FIREWALL_RULE_DESCRIPTION}" \
    --source-ranges=35.191.0.0/16,130.211.0.0/22 || echo "Failed to create firewall rules"

    # eventueel health check nog op aparte poort maar lijkt me voldoende als enkel HTTP binnen het netwerk van google toegelaten wordt om hier ook ineens de health check op te doen?
}