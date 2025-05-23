#!/bin/bash
configure_http_https_firewall_rule() {
    echo "Firewall Rule: $HTTP_FIREWALL_RULE"

    if gcloud compute firewall-rules describe "$HTTP_FIREWALL_RULE" \
        --format="value(name)" &>/dev/null; then
        echo "Firewall rule $HTTP_FIREWALL_RULE already exists, skipping"
    else
        echo "Creating HTTP firewall rule: $HTTP_FIREWALL_RULE"
        gcloud compute firewall-rules create "$HTTP_FIREWALL_RULE" \
        --network=default \
        --allow tcp:80 \
        --target-tags $TARGET_TAG \
        --direction INGRESS \
        --priority 1000 \
        --description="${HTTP_FIREWALL_RULE_DESCRIPTION}" \
        --source-ranges=35.191.0.0/16,130.211.0.0/22 || handle_error "Failed to create firewall rule $HTTP_FIREWALL_RULE"
    fi

    # eventueel health check nog op aparte poort maar lijkt me voldoende als enkel HTTP binnen het netwerk van google toegelaten wordt om hier ook ineens de health check op te doen?
}