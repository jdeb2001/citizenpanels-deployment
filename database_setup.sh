#!/bin/bash
create_database_instance() {
  echo "Binding correct policies for SQL"
    gcloud projects add-iam-policy-binding $PROJECT_ID \
        --member="user:${CURRENT_ACCOUNT}" \
        --role="roles/cloudsql.admin" \
        --quiet \
        --condition=None

    if gcloud sql instances describe "$SQL_INSTANCE_NAME" \
      --project="$PROJECT_ID" \
      --region="$REGION" &>/dev/null; then
      echo "Cloud SQL instance $SQL_INSTANCE_NAME already exists, skipping."
    else
      echo "Creating Cloud SQL instance $SQL_INSTANCE_NAME"
     gcloud sql instances create $SQL_INSTANCE_NAME \
    --database-version=$DB_VERSION \
    --region "$REGION" \
    --tier="$DB_TIER" \
    --availability-type=REGIONAL \
    --project="$PROJECT_ID" \
    --edition=ENTERPRISE \
    --network="$NETWORK" || echo "Exists already, skipping"
    fi
}


wait_for_sql_ip() {
  echo -n "Waiting for private IP… "
until SQL_IP=$(
         gcloud sql instances describe $SQL_INSTANCE_NAME \
           --format='value(ipAddresses[1].ipAddress)'
       ) && [[ -n "$SQL_IP" ]]; do
  echo -n "."
  sleep 5
done
echo " done."   
echo "Cloud SQL private IP: $SQL_IP"
}

create_db_password_secret() {
  echo "Setting up database password secret $DB_PASSWORD_SECRET..."
  if ! $AUTO_GEN; then
    echo "Using custom-supplied password"
    DB_PASSWORD="$CUSTOM_DB_PASSWORD"
  else
    echo "No password was supplied. A password for the app will be auto-generated."
    DB_PASSWORD=""
  fi
  if gcloud secrets describe $DB_PASSWORD_SECRET &>/dev/null; then
    if ! $AUTO_GEN; then
      echo "Secret exists, adding new version with custom password."
      echo -n "$DB_PASSWORD" | \
        gcloud secrets versions add $DB_PASSWORD_SECRET \
          --data-file=- \
          --quiet
    else
      echo "Database secret already exists. Skipping this step."
    fi
  else 
    if $AUTO_GEN; then
      echo "No secret found: generating random password and creating the secret."
      DB_PASSWORD="$(openssl rand -base64 18)"
    else
      echo "No secret found: creating with custom password."
    fi
    echo -n "$DB_PASSWORD" | \
      gcloud secrets create $DB_PASSWORD_SECRET \
        --data-file=- \
        --replication-policy="automatic"
    echo "Secret $DB_PASSWORD_SECRET created"
  fi

  DB_PASSWORD=$(gcloud secrets versions access latest --secret="burgerpanel-db-password")
}

create_database_in_instance() {
  echo "Creating database in instance $SQL_INSTANCE_NAME..."
  gcloud sql databases create "$DATABASE_NAME" \
   --instance="$SQL_INSTANCE_NAME" \
   --quiet || echo "Database already exists, skipping."
  if gcloud sql users list --instance="$SQL_INSTANCE_NAME" \
    --filter="name:$DB_USER_NAME" --format="value(name)" | grep -q .; then
      echo "SQL user $DB_USER_NAME already exists. Password will remain unchanged."
  else
    echo "Creating $DB_USER_NAME on instance $SQL_INSTANCE_NAME..."
    gcloud sql users create $DB_USER_NAME \
      --instance="$SQL_INSTANCE_NAME" \
      --host='%' \
      --password="$DB_PASSWORD" \
    && echo "Created SQL user appuser." \
    || echo "Failed to create SQL user $DB_USER_NAME"
  fi
}