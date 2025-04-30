#!/bin/bash
set -x
exec > /var/log/startup-script.log 2>&1
echo "Startup script initiated at $(date)"

#TODO: moeten log messages in onze scripts in het Engels of in het Nederlands verwerkt worden?

# 0) set HOME variable as /root
export HOME=/root

# 1)
echo "Updating packages and installing necessary tools..."
sudo apt-get update
sudo apt-get install -y apt-transport-https ca-certificates curl gnupg unzip git nodejs npm

# 2)
echo "Adding Microsoft package repository and installing the .NET runtime..."
curl https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor > microsoft.gpg
sudo install -o root -g root -m 644 microsoft.gpg /etc/apt/trusted.gpg.d/microsoft.gpg
rm microsoft.gpg
echo "deb [arch=amd64] https://packages.microsoft.com/repos/microsoft-debian-bookworm-prod bookworm main" | sudo tee /etc/apt/sources.list.d/microsoft-prod.list
sudo apt-get update
sudo apt-get install -y aspnetcore-runtime-8.0 dotnet-sdk-8.0

# 3)
echo "Configureren van iptables..."
sudo iptables -t nat -A PREROUTING -p tcp --dport 80 -j REDIRECT --to-port 5000
# sudo iptables -t nat -A PREROUTING -p tcp --dport 443 -j REDIRECT --to-port 5001

# 4)
echo "Ophalen van deploy token uit metadata service..."
# is het wel secure dat hier gebruik gemaakt wordt van http? lijkt me niet super veilig...
# voorlopig houden om na te vragen
DEPLOY_USER=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/deploy-user)
DEPLOY_TOKEN=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/deploy-token)
SQL_PASSWORD=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/sql-password)
RESEND_TOKEN=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/resend-token)
# PROJECT_ID=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/project-id)
# REGION=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/region)
# SQL_INSTANCE_NAME=$(curl -s -H "Metadata-Flavor: Google" http://metadata.google.internal/computeMetadata/v1/instance/attributes/sql-instance-name)
echo "Ophalen van Cloud SQL IP adres uit metadata..."
# TODO: appsettings.json file aanpassen via command line
SQL_IP=$(curl -s -H "Metadata-Flavor: Google" \
    http://metadata.google.internal/computeMetadata/v1/instance/attributes/sql-ip)
export ConnectionStrings__BurgerPanelDbContextConnection="Host=${SQL_IP};Database=BurgerPanels;Port=5432;Username=appuser;Password=${SQL_PASSWORD}"
echo "Cloud SQL IP retrieved from metadata: $SQL_IP"
echo ">>> Raw metadata/sql-ip: <<<"
curl -v -H "Metadata-Flavor: Google" \
     http://metadata.google.internal/computeMetadata/v1/instance/attributes/sql-ip || true
echo ">>> Derived SQL_IP variable: [$SQL_IP]"


#4b) Cloud SQL Auth proxy
# wget https://dl.google.com/cloudsql/cloud_sql_proxy.linux.amd64 -O cloud_sql_proxy
# chmod +x cloud_sql_proxy

# ./cloud_sql_proxy \
#   -instances=${PROJECT_ID}:${REGION}:${SQL_INSTANCE_NAME}=tcp:5432 \
 #  -credential_file=/path/to/your/sa-key.json &

echo "Nodige gegevens zijn verzameld."

# 5)
echo "Cloning Git repository..."
REPO_HTTPS_URL="https://${DEPLOY_USER}:${DEPLOY_TOKEN}@gitlab.com/kdg-ti/integratieproject-1/202425/11_noname-2/development.git"
CLONE_DIR="/home/$(whoami)/dotnet"
git clone --branch "Jules_Branch" \
 "$REPO_HTTPS_URL" "$CLONE_DIR"

# TODO: eigenlijk is het veel beter om dit building proces naar een CI pipeline te converteren zodat deploy time VEEEEEL sneller zou kunnen gaan
# op een halve core een hele dotnet applicatie bouwen is echt niet te doen...

# 6)
echo "Final adjustments before building..."
cd $CLONE_DIR/UI-MVC/ClientApp
ASPNETCORE_ENVIRONMENT="Development"
mv Package.json package.json

echo "Building the .NET application..."
cd "$CLONE_DIR"
dotnet publish --configuration Release

# 7)
echo "Starten van de .NET applicatie..."
cd "$CLONE_DIR/UI-MVC/bin/Release/net8.0/publish"
#TODO: HTTPS voorzien vanuit Kestrel mogelijks of andere oplossing voor HTTPS?
dotnet UI-MVC.dll --urls "http://0.0.0.0:5000"
echo "Startup script voltooid"