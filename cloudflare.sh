#!/bin/bash

# Functie om DNS A-records op Cloudflare te updaten met het IP adres van de Load Balancer
update_cloudflare_dns() {
  local name=$1
  local ip=$2


  local existing=$(curl -s -X GET "https://api.cloudflare.com/client/v4/zones/${CLOUDFLARE_ZONE_ID}/dns_records?type=A&name=${name}" \
    -H "Authorization: Bearer ${CLOUDFLARE_TOKEN}" \
    -H "Content-Type: application/json" \
    | jq -r '.result[0].id')

  if [[ "$existing" != "null" && -n "$existing" ]]; then
    echo "Updating Cloudflare A record for ${name} → ${ip}"
    curl -s -X PUT "https://api.cloudflare.com/client/v4/zones/${CLOUDFLARE_ZONE_ID}/dns_records/${existing}" \
      -H "Authorization: Bearer ${CLOUDFLARE_TOKEN}" \
      -H "Content-Type: application/json" \
      --data "{\"type\":\"A\",\"name\":\"${name}\",\"content\":\"${ip}\",\"ttl\":1,\"proxied\":true}" \
      | jq
  else
    echo "Creating Cloudflare A record for ${name} → ${ip}"
    curl -s -X POST "https://api.cloudflare.com/client/v4/zones/${CLOUDFLARE_ZONE_ID}/dns_records" \
      -H "Authorization: Bearer ${CLOUDFLARE_TOKEN}" \
      -H "Content-Type: application/json" \
      --data "{\"type\":\"A\",\"name\":\"${name}\",\"content\":\"${ip}\",\"ttl\":1,\"proxied\":true}" \
      | jq
  fi
}

# Cloudflare DNS challenge: nodig om ons HTTPS certificaat succesvol te laten activeren op Google Cloud
update_cloudflare_dns_challenge() {
  # 1. Retrieve the raw record (with trailing dots)
  local rec
  rec=$(gcloud certificate-manager dns-authorizations describe "$DNS_AUTH_NAME" \
    --location=global \
    --format="value(dnsResourceRecord.name,dnsResourceRecord.type,dnsResourceRecord.data)")

  echo "$rec"

  # 2. Read into variables and strip trailing dots
  local name type data
  read -r name type data <<< "$rec"
  name="${name%.}"    # remove trailing dot
  data="${data%.}"    # remove trailing dot

  echo "Upserting DNS challenge CNAME: $name -> $data"

  # 3. Check for an existing record
  local existing
  existing=$(curl -s \
    -H "Authorization: Bearer ${CLOUDFLARE_TOKEN}" \
    -H "Content-Type: application/json" \
    "https://api.cloudflare.com/client/v4/zones/${CLOUDFLARE_ZONE_ID}/dns_records?type=${type}&name=$(printf '%s' "$name" | jq -sRr @uri)" \
    | jq -r '.result[0].id')

  # 4. Prepare payload
  local payload
  payload=$( jq -nc \
    --arg type "$type" \
    --arg name "$name" \
    --arg content "$data" \
    '{type: $type, name: $name, content: $content, ttl: 120, proxied: false}' )

  # 5. Use PATCH for updates, POST for new records
  if [[ -n "$existing" && "$existing" != "null" ]]; then
    curl -s -X PATCH \
      -H "Authorization: Bearer ${CLOUDFLARE_TOKEN}" \
      -H "Content-Type: application/json" \
      "https://api.cloudflare.com/client/v4/zones/${CLOUDFLARE_ZONE_ID}/dns_records/${existing}" \
      --data "$payload" \
      | jq -r '.success'
  else
    curl -s -X POST \
      -H "Authorization: Bearer ${CLOUDFLARE_TOKEN}" \
      -H "Content-Type: application/json" \
      "https://api.cloudflare.com/client/v4/zones/${CLOUDFLARE_ZONE_ID}/dns_records" \
      --data "$payload" \
      | jq -r '.success'
  fi
}