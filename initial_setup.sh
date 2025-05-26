#!/bin/bash
# Enable necessary APIs in the selected Google Cloud project
enable_apis() {
    echo "Enabling necessary APIs in Google Cloud project..."
    gcloud services enable sqladmin.googleapis.com \
    servicenetworking.googleapis.com \
    cloudbilling.googleapis.com \
    compute.googleapis.com \
    aiplatform.googleapis.com \
	  dns.googleapis.com \
	  cloudresourcemanager.googleapis.com \
	  storage-api.googleapis.com \
    storage-component.googleapis.com \
	  iam.googleapis.com \
	  redis.googleapis.com \
	  secretmanager.googleapis.com \
    certificatemanager.googleapis.com \
    --quiet
}

# Helper functie die checkt of curl en jq geinstalleerd zijn op uw systeem.
check_prerequisites() {
  echo "Checking curl, jq and openssl installation..."
  if ! command -v curl &>/dev/null; then
    echo "Curl not installed, installing now. Enter your password if you are prompted to do so."
    sudo apt-get install -y curl jq openssl
  fi
}

# Aanmaken van een nieuw Google Cloud project indien deze nog niet bestaat,
# dit project zal ook als default actief project gemarkeerd worden
create_project() {
  if [[ -z "$PROJECT_ID" ]]; then
    handle_error "Error: Project ID is not set. Make sure this is set in config.sh first."
  fi
  echo "Creating project $PROJECT_ID"
  if ! gcloud projects describe "$PROJECT_ID" &>/dev/null; then
    gcloud projects create "$PROJECT_ID" \
      --name="$PROJECT_NAME" \
      ${ORGANIZATION_ID:+--organization="$ORGANIZATION_ID"} \
      ${FOLDER_ID:+--folder="$FOLDER_ID"}
  else
    echo "Project $PROJECT_ID already exists, skipping creation."
  fi

  echo "➡️  Setting active project to $PROJECT_ID"
  gcloud config set project "$PROJECT_ID" --quiet
}


# Automatisch linken van een billing account aan de hand van een billing account ID
link_billing() {
  if [[ -z "$PROJECT_ID" ]]; then
    handle_error "Error: Project ID is not set. Make sure this is set in config.sh first."
  fi

  if [[ -z "$BILLING_ACCOUNT_ID" ]]; then
    handle_error "Error: Billing Account ID is not set. Make sure this is set in config.sh first."
  fi

  # check of billing account bestaat
  if ! gcloud billing accounts describe "$BILLING_ACCOUNT_ID" &> /dev/null; then
    handle_error "Error: Billing account $BILLING_ACCOUNT_ID not found or you don't have permission to view it"
  fi

  echo "Linking billing account to $PROJECT_ID..."
  if ! gcloud billing projects link "$PROJECT_ID" \
    --billing-account="$BILLING_ACCOUNT_ID" \
    --quiet; then
      handle_error "Error: failed to link billing account."
  fi
}

# Secret bijhouden met verschillende waarden voor de .env file
create_env_secret() {
  if gcloud secrets describe $DOTENV_SECRET_NAME --project="$PROJECT_ID" &>/dev/null; then
    echo "Adding new version to $DOTENV_SECRET_NAME…"
    gcloud secrets versions add dotenv \
      --data-file=.env \
      --project="$PROJECT_ID" \
      --quiet
  else
    echo "Creating dotenv secret…"
    gcloud secrets create $DOTENV_SECRET_NAME \
      --data-file=.env \
      --replication-policy="automatic" \
      --project="$PROJECT_ID" \
      --quiet
  fi
}
