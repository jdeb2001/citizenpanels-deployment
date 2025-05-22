#!/bin/bash
update_cloudflare_dns() {
  local name=$1
  local ip=$2

  # see if a record already exists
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

update_cloudflare_dns_challenge() {
  local rec
  rec=$(gcloud certificate-manager dns-authorizations describe "$DNS_AUTH_NAME" \
    --location=global \
    --format="value(dnsResourceRecord.name,dnsResourceRecord.type,dnsResourceRecord.data)")

  local name type data
  read -r name type data <<< "$rec"

  echo "Upserting DNS challenge CNAME: $name -> $data"

  local existing
  existing=$(curl -s -X GET "https://api.cloudflare.com/client/v4/zones/${CLOUDFLARE_ZONE_ID}/dns_records?type=${type}&name=${name}" \
    -H "Authorization: Bearer ${CLOUDFLARE_TOKEN}" \
    -H "Content-Type: application/json" \
    | jq -r '.result[0].id')

  
  local payload
  payload=$( jq -nc \
    --arg type "$type" \
    --arg name "$name" \
    --arg content "$data" \
    '{type: $type, name: $name, content: $content, ttl: 120, proxied: false}' )


  if [[ -n "$existing" && "$existing" != "null" ]]; then
    curl -s -X PUT "https://api.cloudflare.com/client/v4/zones/${CLOUDFLARE_ZONE_ID}/dns_records/${existing}" \
      -H "Authorization: Bearer ${CLOUDFLARE_TOKEN}" \
      -H "Content-Type: application/json" \
      --data "$payload" \
      | jq -r '.success'
  else
    curl -s -X POST "https://api.cloudflare.com/client/v4/zones/${CLOUDFLARE_ZONE_ID}/dns_records" \
      -H "Authorization: Bearer ${CLOUDFLARE_TOKEN}" \
      -H "Content-Type: application/json" \
      --data "$payload" \
      | jq -r '.success'
  fi
}