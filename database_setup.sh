#!/bin/bash

# Maakt een database instantie aan op Google Cloud (nog niet de databank zelf)
create_database_instance() {
  # Eerst zeker zijn dat de ingelogde gebruiker de juiste permissions heeft om met Cloud SQL te werken
  echo "Binding correct policies for SQL"
  CURRENT_ACCOUNT="$(gcloud config get-value account)"
    gcloud projects add-iam-policy-binding $PROJECT_ID \
        --member="user:${CURRENT_ACCOUNT}" \
        --role="roles/cloudsql.admin" \
        --quiet \
        --condition=None

# Dan een controle om te zien of de database instantie al bestaat of niet
# Zo niet, wordt een nieuwe database instantie aangemaakt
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
    --availability-type=$DB_AVAILABILITY_TYPE \
    --project="$PROJECT_ID" \
    --edition=$DB_EDITION \
    --network="$NETWORK" || echo "Exists already, skipping"
    fi
}


# Functie die wacht tot het privé IP adres van de databank beschikbaar komt
wait_for_sql_ip() {
  echo -n "Waiting for private IP… "
until SQL_IP=$(
         gcloud sql instances describe $SQL_INSTANCE_NAME \
           --format='value(ipAddresses[1].ipAddress)'
       ) && [[ -n "$SQL_IP" ]]; do
  echo -n "."
  sleep 5
done
echo "Done."   
echo "Cloud SQL private IP: $SQL_IP"
}


# Maakt in secret manager een nieuwe secret aan met het (automatisch gegenereerd) wachtwoord voor de 'appuser' op de databank
# AUTO_GEN bepaalt of de gebruiker de optie voor een eigen wachtwoord te gebruiken heeft meegegeven of niet
create_db_password_secret() {
  echo "Setting up database password secret $DB_PASSWORD_SECRET..."
  if ! $AUTO_GEN; then
    echo "Using custom-supplied password"
    DB_PASSWORD="$CUSTOM_DB_PASSWORD"
  else
    echo "No password was supplied. A password for the app will be auto-generated."
    DB_PASSWORD=""
  fi
  # als de secret al bestaat, zal een nieuwe versie toegevoegd worden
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

# Functie voor een databank in de instantie te maken + de gebruiker die de .NET applicatie gebruikt om op de database te raken
create_database_in_instance() {
  echo "Database: $DATABASE_NAME on $SQL_INSTANCE_NAME"

  if gcloud sql databases describe "$DATABASE_NAME" \
    --instance="$SQL_INSTANCE_NAME" \
    --project="$PROJECT_ID" &>/dev/null; then
      echo "Database $DATABASE_NAME already exists, skipping creation"
  else
    echo "Creating database in instance $SQL_INSTANCE_NAME..."
    gcloud sql databases create "$DATABASE_NAME" \
    --instance="$SQL_INSTANCE_NAME" \
    --project="$PROJECT_ID"\
    --quiet || echo "Database already exists, skipping." \
    || handle_error "Error: failed to create database in SQL instance."
  fi

  # Database gebruiker voor .NET applicatie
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