#!/bin/bash
# Maakt een SSL certificaat aan binnen Google Certifiacte Manager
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

# Aanmaken certificate map
# Certificate map bevat eigenlijk een lijst van mogelijke hostnames waarvoor het certificaat geldig kan zijn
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

# Aanmaken certificate map entry
create_certificate_map_entry() {
  echo "Creating Map Entry $MAP_ENTRY_NAME in $CERT_MAP_NAME…"
  if ! gcloud certificate-manager maps entries describe "$MAP_ENTRY_NAME" \
       --map="$CERT_MAP_NAME" --location=global &>/dev/null; then
  # Wildcard entry: oorspronkelijk onderdeel van multi-tenancy implementatie
  # We hebben uiteindelijk besloten om dit niet uit te werken maar ik heb deze erin gelaten om aan te tonen dat ik er toch even mee bezig geweest ben 
    gcloud certificate-manager maps entries create "$MAP_ENTRY_NAME" \
      --map="$CERT_MAP_NAME" \
      --location=global \
      --certificates="$CERTIFICATE_NAME" \
      --hostname="$RECORD_WILDCARD" \
      || handle_error "Failed to create Map Entry $MAP_ENTRY_NAME"
  else
    echo "Map Entry $MAP_ENTRY_NAME already exists in $CERT_MAP_NAME"
  fi

  # Apex Map Entry: dit was een klein deel van de multi-tenancy implementatie
  # met certificate manager kunnen we eigenlijk 2 entries maken: 1 voor citizenpanel.net en 1 voor *.citizenpanel.net
  echo "Creating Apex Map Entry in $CERT_MAP_NAME..."
  if ! gcloud certificate-manager maps entries describe $APEX_MAP_ENTRY_NAME \
    --map="$CERT_MAP_NAME" --location=global &>/dev/null; then

    gcloud certificate-manager maps entries create "$APEX_MAP_ENTRY_NAME" \
      --map="$CERT_MAP_NAME" \
      --location=global \
      --certificates="$CERTIFICATE_NAME" \
      --hostname="$RECORD_BASE" || handle_error "Failed to create Map Entry $APEX_MAP_ENTRY_NAME"
  else
    echo "Map Entry $APEX_MAP_ENTRY_NAME already exists in $CERT_MAP_NAME"
  fi
}