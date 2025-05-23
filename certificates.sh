#!/bin/bash
create_ssl_certificate() {
  echo "Certificate: $CERTIFICATE_NAME"
  if gcloud certificate-manager certificates describe "$CERTIFICATE_NAME" \
    --location=global &>/dev/null; then
    echo "Certificate $CERTIFICATE_NAME already exists, skipping"
  else
    echo "Creating Certificate Manager wildcard cert for $DNS_NAME…"
    gcloud certificate-manager certificates create "$CERTIFICATE_NAME" \
          --location=global \
          --domains="$RECORD_BASE,$RECORD_WILDCARD" \
          --dns-authorizations="$DNS_AUTH_NAME" \
          || echo "Failed to create CM wildcard cert"
  fi
}

wait_for_cert() {
  echo -n "⏳ Waiting for CM cert $CERTIFICATE_NAME to become ACTIVE"
  local count=0 state
  until state=$(gcloud certificate-manager certificates describe "$CERTIFICATE_NAME" \
                     --location=global \
                     --format="get(managed.state)") \
        && [[ $state == "ACTIVE" ]]; do
    if (( count > TIMEOUT )); then
      echo
      handle_error "Timeout waiting for CM cert (state: $state)"
    fi
    echo -n "."
    sleep 15
    ((count++))
  done
  echo " — ACTIVE!"
}

create_certificate_map() {
  echo "Creating Certificate Map $CERT_MAP_NAME…"
  if ! gcloud certificate-manager maps describe "$CERT_MAP_NAME" \
       --location=global &>/dev/null; then

    gcloud certificate-manager maps create "$CERT_MAP_NAME" \
      --location=global \
      || handle_error "Failed to create Certificate Map $CERT_MAP_NAME"
  else
    echo "Certificate Map $CERT_MAP_NAME already exists"
  fi
}

create_certificate_map_entry() {
  echo "Creating Map Entry $MAP_ENTRY_NAME in $CERT_MAP_NAME…"
  if ! gcloud certificate-manager maps entries describe "$MAP_ENTRY_NAME" \
       --map="$CERT_MAP_NAME" --location=global &>/dev/null; then

    gcloud certificate-manager maps entries create "$MAP_ENTRY_NAME" \
      --map="$CERT_MAP_NAME" \
      --location=global \
      --certificates="$CERTIFICATE_NAME" \
      --hostname="$RECORD_BASE" \
      --hostname="$RECORD_WILDCARD" \
      || handle_error "Failed to create Map Entry $MAP_ENTRY_NAME"
  else
    echo "Map Entry $MAP_ENTRY_NAME already exists in $CERT_MAP_NAME"
  fi
}