#!/bin/bash
# Functie om de nodige informatie die we nodig hebben voor de VMs van onze Redis memorystore op te halen
extract_redis_info() {
  echo -n "Waiting for Redis to be ready"
  until gcloud redis instances describe $REDIS_INSTANCE_NAME \
    --region=$REGION \
    --format="get(state)" \
    | grep -q READY; do
    echo -n .
    sleep 5
  done
  echo "Redis is Ready!"

  # Host-adres, poort en auth key ophalen 

  read REDIS_HOST REDIS_PORT <<< \
  $(gcloud redis instances describe $REDIS_INSTANCE_NAME \
      --region=$REGION \
      --format="value(host,port)")
  # REDIS_HOST=$(gcloud redis instances describe $REDIS_INSTANCE_NAME \
  #   --region=$REGION \
  #   --format="get(host)") || handle_error "Failed to fetch Redis host"
  # REDIS_PORT=$(gcloud redis instances describe $REDIS_INSTANCE_NAME \
  #   --region=$REGION \
  #   --format="get(port)") || handle_error "Failed to fetch Redis port"

  REDIS_AUTH=$(gcloud redis instances get-auth-string $REDIS_INSTANCE_NAME \
    --region=$REGION \
    --format="value(authString)") || handle_error "Failed to fetch Redis auth string"
  
  echo "Redis is ready at $REDIS_HOST:$REDIS_PORT"
}

 # is deze functie eigenlijk nodig? want deze doet niet echt veel
# store_redis_secret() {
#   echo "---- Redis Auth Secret $REDIS_AUTH_SECRET ----"
#   if ! gcloud secrets describe $REDIS_AUTH_SECRET &>/dev/null; then
#     echo -n "$REDIS_AUTH" | \
#       gcloud secrets create $REDIS_AUTH_SECRET \
#         --data-file=- \
#         --replication-policy="automatic" \
#         --project="$PROJECT_ID" || handle_error "Failed to create secret $REDIS_AUTH_SECRET"
#     echo "Created Secret Manager secret $REDIS_AUTH_SECRET"
#   else
#     echo "Secret Manager already has $REDIS_AUTH_SECRET, skipping"
#   fi
# }

# Redis memorystore aanmaken
create_redis_datastore() {
  echo "---- Redis instance: $REDIS_INSTANCE_NAME ----"
  if gcloud redis instances describe "$REDIS_INSTANCE_NAME" \
    --region="$REGION" &>/dev/null; then
    echo "Redis instance $REDIS_INSTANCE_NAME already exists, skipping creation"
  else
    echo "Creating Redis instance $REDIS_INSTANCE_NAME..."
    gcloud redis instances create $REDIS_INSTANCE_NAME \
    --tier=$REDIS_TIER \
    --size=$REDIS_SIZE \
    --region=$REGION \
    --redis-version=$REDIS_VERSION \
    --network=$NETWORK \
    --connect-mode=$REDIS_CONNECT_MODE \
    --display-name="$REDIS_INSTANCE_NAME" \
    --enable-auth \
    --quiet || handle_error "Failed to create Redis instance $REDIS_INSTANCE_NAME"
  fi
}