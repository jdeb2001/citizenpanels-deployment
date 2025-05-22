#!/bin/bash
get_current_caller() {
  acct=$(gcloud auth list \
    --filter="status:ACTIVE" \
    --format="value(account)")
  if [[ "$acct" == *.gserviceaccount.com ]]; then
    echo "serviceAccount:${acct}"
  else
    echo "user:${acct}"
  fi
}

create_bucket_service_account() {
  echo "Creating Cloud Bucket service account..."
  if ! gcloud iam service-accounts describe "$SERVICE_ACCOUNT_EMAIL" \
     --project="$PROJECT_ID" &>/dev/null; then

  echo "Creating service account $SERVICE_ACCOUNT_EMAIL…"
  gcloud iam service-accounts create "$SERVICE_ACCOUNT_NAME" \
    --display-name="Bucket Service Account" \
    --project="$PROJECT_ID" \
    --quiet
  else
  echo "Service account $SERVICE_ACCOUNT_EMAIL already exists."
  fi

  CALLER="$(get_current_caller)"
  echo "Granting $CALLER the serviceAccountUser role on $SERVICE_ACCOUNT_EMAIL"
  gcloud iam service-accounts add-iam-policy-binding "$SERVICE_ACCOUNT_EMAIL" \
  --member="$CALLER" \
  --role="roles/iam.serviceAccountUser" \
  --project="$PROJECT_ID" \
  --quiet
}

create_bucket() {
    if gcloud storage buckets list --project="$PROJECT_ID" | grep -q $BUCKET_NAME; then
        echo "Bucket $BUCKET_NAME already exists. Skipping..."
    else
        echo "Creating bucket..."
        gcloud storage buckets create gs://$BUCKET_NAME \
            --project="$PROJECT_ID" \
            --location=$BUCKET_LOCATION \
            --uniform-bucket-level-access
    fi

    # moet er hier nog iets anders gedaan worden voorlopig?
}