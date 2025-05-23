#!/bin/bash
set -x

# 0) set HOME variable as /root
export HOME=/root

setup_internal_logging() {
    exec > /var/log/startup-script.log 2>&1
    echo "Startup script initiated at $(date)"
}

add_microsoft_package_repo() {
    echo "Adding Microsoft package repository and installing the .NET runtime..."
    curl https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor > microsoft.gpg
    sudo install -o root -g root -m 644 microsoft.gpg /etc/apt/trusted.gpg.d/microsoft.gpg
    rm microsoft.gpg
    echo "deb [arch=amd64] https://packages.microsoft.com/repos/microsoft-debian-bookworm-prod bookworm main" | sudo tee /etc/apt/sources.list.d/microsoft-prod.list
}


update_packages() {
    echo "Updating packages and installing necessary tools..."
    sudo apt-get update
    sudo apt-get install -y apt-transport-https ca-certificates curl gnupg unzip git nodejs npm jq aspnetcore-runtime-8.0 dotnet-sdk-8.0
}

retrieve_metadata() {
    echo "Retrieving deploy token and other metadata from the metadata service..."
    DEPLOY_USER=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/deploy-user)
    DEPLOY_TOKEN=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/deploy-token)
    SQL_PASSWORD=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/sql-password)
    RESEND_TOKEN=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/resend-token)
    GEMINI_TOKEN=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/gemini-token)
    GIT_BRANCH=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/git-branch)
    GEMEENTE_API=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/gemeente-api)
    DEELGEMEENTE_API=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/deelgemeente-api)
    REDIS_HOST=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/redis-host)
    REDIS_PORT=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/redis-port)
    # TODO: redis auth token naar secret manager verhuizen (denk best met een IAM service account)
    REDIS_AUTH=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/redis-auth)
    ACCESS_TOKEN=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token \
    | jq -r .access_token)
    PROJECT_ID=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/project/project-id)
    CA_PEM=$(curl -s \
  -H "Authorization: Bearer ${ACCESS_TOKEN}" \
  "https://redis.googleapis.com/v1/projects/${PROJECT_ID}/locations/europe-west1/instances/redis-instance" \
  | jq -r '.serverCaCerts[0].cert')
    # REGION=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/region)
    # SQL_INSTANCE_NAME=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/sql-instance-name)
    echo "Ophalen van Cloud SQL IP adres uit metadata..."
    SQL_IP=$(curl -s -H "Metadata-Flavor: Google" \
        http://metadata.google.internal/computeMetadata/v1/instance/attributes/sql-ip)
    export ConnectionStrings__BurgerPanelDbContextConnection="Host=${SQL_IP};Database=BurgerPanels;Port=5432;Username=appuser;Password=${SQL_PASSWORD}"
    export GCloud__ProjectId=ip1-deployment
    export GCloud__Storage__BucketName=kdg-noname-11-bucket
    
    echo "Cloud SQL IP retrieved from metadata: $SQL_IP"
    echo ">>> Raw metadata/sql-ip: <<<"
    curl -v -H "Metadata-Flavor: Google" \
        http://metadata.google.internal/computeMetadata/v1/instance/attributes/sql-ip || true
    echo ">>> Derived SQL_IP variable: [$SQL_IP]"

    # echo "${CA_PEM}" > /tmp/redis-server-ca.pem
    # sudo mv /tmp/redis-server-ca.pem /usr/local/share/ca-certificates/redis-memorystore-ca.crt
    # sudo update-ca-certificates

    export REDIS__Configuration="$REDIS_HOST:$REDIS_PORT,password=$REDIS_AUTH,abortConnect=False"
    echo "Necessary data was collected."
    
}

write_env_file() {
    echo "Writing systemd environment variables"
    sudo mkdir -p /etc/ui-mvc
    sudo chmod 755 /etc/ui-mvc
    local envfile=/etc/ui-mvc/environment
    sudo tee "$envfile" > /dev/null <<EOF
ConnectionStrings__BurgerPanelDbContextConnection=$ConnectionStrings__BurgerPanelDbContextConnection
GCloud__ProjectId=$GCloud__ProjectId
GCloud__Storage__BucketName=$GCloud__Storage__BucketName
REDIS__Configuration=$REDIS__Configuration
RESEND_TOKEN=$RESEND_TOKEN
GEMINI_TOKEN=$GEMINI_TOKEN
GEMEENTE_API=$GEMEENTE_API
DEELGEMEENTE_API=$DEELGEMEENTE_API
EOF
    sudo chmod 600 "$envfile"
}

clone_dev_repository() {
    echo "Cloning Git repository..."
    REPO_HTTPS_URL="https://${DEPLOY_USER}:${DEPLOY_TOKEN}@gitlab.com/kdg-ti/integratieproject-1/202425/11_noname-2/development.git"
    CLONE_DIR="/home/$(whoami)/dotnet"
    git clone --branch "${GIT_BRANCH:-main}" "$REPO_HTTPS_URL" "$CLONE_DIR"
}

build_application() {
    echo "Building the .NET application..."
    cd "$CLONE_DIR"
    dotnet publish --configuration Release
}

install_systemd_service() {
    echo "Installing application systemd service..."
    local svc_user=ui-mvc
    local publish_dir="$CLONE_DIR/UI-MVC/bin/Release/net8.0/publish"
    local svc_file=/etc/systemd/system/ui-mvc.service

    echo "Creating service user..."
    if ! id -u $svc_user >/dev/null 2>&1; then
        sudo useradd -r -m -d /home/ui-mvc -s /usr/sbin/nologin -U $svc_user
        sudo chmod 700 /home/ui-mvc 
    fi

    echo "Chown publish dir to $svc_user"
    sudo mkdir -p "$publish_dir"
    sudo chown -R $svc_user:$svc_user "$publish_dir"

    echo "Write systemd unit"
    sudo tee "$svc_file" > /dev/null <<EOF
[Unit]
Description=UI-MVC ASP.NET Core Application
After=network.target

[Service]
AmbientCapabilities=CAP_NET_BIND_SERVICE
User=$svc_user
Group=$svc_user
WorkingDirectory=$publish_dir
EnvironmentFile=/etc/ui-mvc/environment
Environment=ASPNETCORE_ENVIRONMENT=Production
ExecStart=/usr/bin/dotnet UI-MVC.dll --urls http://0.0.0.0:80
Restart=always
RestartSec=10
LimitNOFILE=65536

[Install]
WantedBy=multi-user.target
EOF

    echo "Reload, enable and start"
    sudo systemctl daemon-reload
    sudo systemctl enable ui-mvc.service
    sudo systemctl start ui-mvc.service
    sudo systemctl status ui-mvc.service --no-pager
}

setup_internal_logging
add_microsoft_package_repo
update_packages
retrieve_metadata
write_env_file
clone_dev_repository
build_application
install_systemd_service
echo "Startup script completed."