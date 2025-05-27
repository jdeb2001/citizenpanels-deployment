#!/bin/bash
# Extra file voorzien voor het forceren van een verwijdering van DNS records in Cloud DNS
source ./config.sh
# Requires: jq installed on the machine running this script
force_delete_dns_zone() {
  echo "Purging all non-NS/SOA DNS records from zone $ZONE_NAME…"

  # 1) start a transaction
  gcloud dns record-sets transaction start --zone="$ZONE_NAME"

  # 2) queue a remove for each rdata of each non-NS/SOA RRset
  gcloud dns record-sets list \
    --zone="$ZONE_NAME" \
    --format=json \
  | jq -c '.[] | select(.type!="NS" and .type!="SOA")' \
  | while read -r rec; do
      name=$(jq -r .name  <<<"$rec")
      type=$(jq -r .type  <<<"$rec")
      ttl=$(jq -r .ttl   <<<"$rec")
      # loop every RDATA
      mapfile -t rrdatas < <(jq -r '.rrdatas[]' <<<"$rec")

      for rdata in "${rrdatas[@]}"; do
        echo "  Removing $type record $name → $rdata"
        gcloud dns record-sets transaction remove "$rdata" \
          --name="$name" \
          --type="$type" \
          --ttl="$ttl" \
          --zone="$ZONE_NAME" \
          --quiet \
        || echo "Failed to queue removal of $rdata"
      done
    done

  # 3) execute the batched removals
  gcloud dns record-sets transaction execute --zone="$ZONE_NAME" --quiet

  # 4) finally delete the now-empty zone
  echo "Deleting managed zone $ZONE_NAME…"
  gcloud dns managed-zones delete "$ZONE_NAME" --quiet \
    && echo "Zone $ZONE_NAME removed." \
    || echo "Could not delete zone $ZONE_NAME (still has records?)."
}

  



force_delete_dns_zone