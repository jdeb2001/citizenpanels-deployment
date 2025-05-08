#!/bin/bash
set -x

# 0) set HOME variable as /root
export HOME=/root

setup_internal_logging() {
    exec > /var/log/startup-script.log 2>&1
    echo "Startup script initiated at $(date)"
}


update_packages() {
    echo "Updating packages and installing necessary tools..."
    sudo apt-get update
    sudo apt-get install -y apt-transport-https ca-certificates curl gnupg unzip git nodejs npm
}
# 1)

add_microsoft_package_repo() {
    echo "Adding Microsoft package repository and installing the .NET runtime..."
    curl https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor > microsoft.gpg
    sudo install -o root -g root -m 644 microsoft.gpg /etc/apt/trusted.gpg.d/microsoft.gpg
    rm microsoft.gpg
    echo "deb [arch=amd64] https://packages.microsoft.com/repos/microsoft-debian-bookworm-prod bookworm main" | sudo tee /etc/apt/sources.list.d/microsoft-prod.list
}

install_dotnet_runtime() {
    sudo apt-get update
    sudo apt-get install -y aspnetcore-runtime-8.0 dotnet-sdk-8.0
}

configure_ip_tables() {
    echo "Configuring IP tables..."
    sudo iptables -t nat -A PREROUTING -p tcp --dport 80 -j REDIRECT --to-port 5000
    # sudo iptables -t nat -A PREROUTING -p tcp --dport 443 -j REDIRECT --to-port 5001
}

retrieve_metadata() {
    echo "Retrieving deploy token and other metadata from the metadata service..."
    DEPLOY_USER=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/deploy-user)
    DEPLOY_TOKEN=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/deploy-token)
    SQL_PASSWORD=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/sql-password)
    RESEND_TOKEN=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/resend-token)
    GEMINI_TOKEN=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/gemini-token)
    GIT_BRANCH=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/git-branch)
    # PROJECT_ID=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/project-id)
    # REGION=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/region)
    # SQL_INSTANCE_NAME=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/sql-instance-name)
    echo "Ophalen van Cloud SQL IP adres uit metadata..."
    SQL_IP=$(curl -s -H "Metadata-Flavor: Google" \
        http://metadata.google.internal/computeMetadata/v1/instance/attributes/sql-ip)
    export ConnectionStrings__BurgerPanelDbContextConnection="Host=${SQL_IP};Database=BurgerPanels;Port=5432;Username=appuser;Password=${SQL_PASSWORD}"
    echo "Cloud SQL IP retrieved from metadata: $SQL_IP"
    echo ">>> Raw metadata/sql-ip: <<<"
    curl -v -H "Metadata-Flavor: Google" \
        http://metadata.google.internal/computeMetadata/v1/instance/attributes/sql-ip || true
    echo ">>> Derived SQL_IP variable: [$SQL_IP]"

    echo "Necessary data was collected."
}

clone_dev_repository() {
    echo "Cloning Git repository..."
    REPO_HTTPS_URL="https://${DEPLOY_USER}:${DEPLOY_TOKEN}@gitlab.com/kdg-ti/integratieproject-1/202425/11_noname-2/development.git"
    CLONE_DIR="/home/$(whoami)/dotnet"
    git clone --branch "$GIT_BRANCH" "$REPO_HTTPS_URL" "$CLONE_DIR"
}

adjust_package_json() {
    echo "Final adjustments before building..."
    cd $CLONE_DIR/UI-MVC/ClientApp
    ASPNETCORE_ENVIRONMENT="Development"
    mv Package.json package.json
}

build_application() {
    echo "Building the .NET application..."
    cd "$CLONE_DIR"
    dotnet publish --configuration Release
}

run_application() {
    echo "Starting the .NET application..."
    cd "$CLONE_DIR/UI-MVC/bin/Release/net8.0/publish"
    dotnet UI-MVC.dll --urls "http://0.0.0.0:5000"
    echo "Startup script voltooid"
}

setup_internal_logging
update_packages
add_microsoft_package_repo
install_dotnet_runtime
configure_ip_tables
retrieve_metadata
clone_dev_repository
adjust_package_json
build_application
run_application