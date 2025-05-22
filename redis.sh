#!/bin/bash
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

  REDIS_HOST=$(gcloud redis instances describe $REDIS_INSTANCE_NAME \
    --region=$REGION \
    --format="get(host)")
  REDIS_PORT=$(gcloud redis instances describe $REDIS_INSTANCE_NAME \
    --region=$REGION \
    --format="get(port)")

  REDIS_AUTH=$(gcloud redis instances get-auth-string $REDIS_INSTANCE_NAME \
    --region=$REGION \
    --format="value(authString)")
  
  echo "Redis available at $REDIS_HOST:$REDIS_PORT"
}

store_redis_secret() {
  if ! gcloud secrets describe $REDIS_AUTH_SECRET &>/dev/null; then
    echo -n "$REDIS_AUTH" | \
      gcloud secrets create $REDIS_AUTH_SECRET \
        --data-file=- \
        --replication-policy="automatic"
    echo "Created Secret Manager secret $REDIS_AUTH_SECRET"
  else
    echo "Secret Manager already has $REDIS_AUTH_SECRET, skipping"
  fi
}

create_redis_datastore() {
  echo "Creating Redis instance $REDIS_INSTANCE_NAME..."
  gcloud redis instances create $REDIS_INSTANCE_NAME \
  --tier=$REDIS_TIER \
  --size=$REDIS_SIZE \
  --region=$REGION \
  --redis-version=$REDIS_VERSION \
  --network=default \
  --connect-mode=PRIVATE_SERVICE_ACCESS \
  --display-name="$REDIS_INSTANCE_NAME" \
  --enable-auth \
  --quiet || echo "Skipping"
}