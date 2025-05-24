#!/bin/bash
# Maakt een DNS zone aan in Google Cloud DNS (voor later nodig als we willen gaan forwarden naar Cloudflare)
ensure_dns_zone() {
    if ! gcloud dns managed-zones describe "$ZONE_NAME" --format="value(name)" &>/dev/null; then
    echo "Creating Cloud DNS managed zone '$ZONE_NAME'…"
    gcloud dns managed-zones create "$ZONE_NAME" \
      --dns-name="$DNS_NAME" \
      --description="Managed zone for $DNS_NAME"
  else
    echo "📂 DNS zone $ZONE_NAME already exists"
  fi
}

# Maakt een CNAME record aan met een DNS challenge die nodig is om ons HTTPS certificaat te laten verifiëren
create_dns_authorization() {
    echo "Creating DNS authorization $DNS_AUTH_NAME for $DNS_NAME…"
  if ! gcloud certificate-manager dns-authorizations describe "$DNS_AUTH_NAME" \
       --location=global &>/dev/null; then

    gcloud certificate-manager dns-authorizations create "$DNS_AUTH_NAME" \
      --domain="${DNS_NAME%\.}" \
      --location=global \
      #|| handle_error "Failed to create DNS authorization"
  else
    echo "DNS authorization $DNS_AUTH_NAME already exists"
  fi

  # fetch the CNAME record you need to add
  record=$(gcloud certificate-manager dns-authorizations describe "$DNS_AUTH_NAME" \
    --location=global \
    --format="value(dnsResourceRecord.name,dnsResourceRecord.type,dnsResourceRecord.data)")

  name=$(echo "$record"  | awk '{print $1}')
  type=$(echo "$record"  | awk '{print $2}')
  data=$(echo "$record"  | awk '{print $3}')

  echo "Ensuring DNS record $name → $data in zone $ZONE_NAME"
  gcloud dns record-sets transaction start --zone="$ZONE_NAME"
  # remove any old challenge
  old=$(gcloud dns record-sets list --zone="$ZONE_NAME" \
    --name="$name" --type="$type" --format="value(rrdatas)")
  if [[ -n "$old" ]]; then
    gcloud dns record-sets transaction remove \
      --zone="$ZONE_NAME" \
      --name="$name" \
      --type="$type" \
      --ttl="$TTL" \
      $old
  fi
  gcloud dns record-sets transaction add \
    --zone="$ZONE_NAME" \
    --name="$name" \
    --type="$type" \
    --ttl="$TTL" \
    $data
  gcloud dns record-sets transaction execute --zone="$ZONE_NAME"
}