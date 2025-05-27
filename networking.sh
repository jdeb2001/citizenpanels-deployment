#!/bin/bash
# Functie om Virtual Private Cloud network op te stellen
setup_private_ip_peering() {
    echo "Checking for existing VPC peering to $SERVICE on network $NETWORK…"
    existing_peering=$(gcloud services vpc-peerings list \
      --network="$NETWORK" \
      --format="value(peering)" 2>/dev/null || true)

    if echo "$existing_peering" | grep -q "^servicenetworking-googleapis-com\$"; then
      echo "Peering already exists (servicenetworking-googleapis-com)."
      echo "Ensuring reserved range $RANGE_NAME exists…"
      if ! gcloud compute addresses describe "$RANGE_NAME" --global &>/dev/null; then
        gcloud compute addresses create "$RANGE_NAME" \
          --global \
          --purpose=VPC_PEERING \
          --addresses="${CIDR%%/*}" \
          --prefix-length="${CIDR##*/}" \
          --network="$NETWORK"
      fi

      echo "Updating peering to add range $RANGE_NAME…"
      gcloud services vpc-peerings update \
        --service="$SERVICE" \
        --network="$NETWORK" \
        --ranges="$RANGE_NAME" \
        --force

    else
      echo "No existing peering found."
      echo "Creating reserved range $CIDR as $RANGE_NAME…"
      gcloud compute addresses create "$RANGE_NAME" \
        --global \
        --purpose=VPC_PEERING \
        --addresses="${CIDR%%/*}" \
        --prefix-length="${CIDR##*/}" \
        --network="$NETWORK"

      echo "Connecting $SERVICE to $NETWORK using range $RANGE_NAME…"
      gcloud services vpc-peerings connect \
        --service="$SERVICE" \
        --network="$NETWORK" \
        --ranges="$RANGE_NAME"
    fi

    echo "---- Final peering status ----"
    gcloud services vpc-peerings list --network="$NETWORK"
}

# Maakt een range van IP adressen aan die de VMs en de databank(en) kunnen gebruiken om met elkaar te communiceren
create_reserved_ip() {
    echo "---- Ensuring reserved static IP exists... ----"
    if gcloud compute addresses describe $LB_IP_NAME --global &>/dev/null; then
    EXISTING_IP=$(gcloud compute addresses describe $LB_IP_NAME \
    --global --format="value(address)")
    echo "$LB_IP_NAME is already reserved at $EXISTING_IP"
    else
        echo "Creating reserved IP..."
        gcloud compute addresses create $LB_IP_NAME \
            --global \
            --project="$PROJECT_ID"
    fi
}