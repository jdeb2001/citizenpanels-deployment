#!/bin/bash
set -x
exec > /var/log/startup-script.log 2>&1
echo "Startup script initiated at $(date)"

# 1)
echo "Updating packages and installing necessary tools..."
sudo apt-get update
sudo apt-get install -y apt-transport-https ca-certificates curl gnupg unzip git

# 2)
echo "Adding Microsoft package repository and installing the .NET runtime..."
curl https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor > microsoft.gpg
sudo install -o root -g root -m 644 microsoft.gpg /etc/apt/trusted.gpg.d/microsoft.gpg
rm microsoft.gpg
echo "deb [arch=amd64] https://packages.microsoft.com/repos/microsoft-debian-bookworm-prod bookworm main" | sudo tee /etc/apt/sources.list.d/microsoft-prod.list
sudo apt-get update
sudo apt-get install -y aspnetcore-runtime-8.0

# 3)
echo "Configureren van iptables..."
sudo iptables -t nat -A PREROUTING -p tcp --dport 80 -j REDIRECT --to-port 5000
sudo iptables -t nat -A PREROUTING -p tcp --dport 443 -j REDIRECT --to-port 5001

# 4)
# TODO: hoe zouden we ervoor kunnen zorgen dat de GitLab serivce account die al op google cloud staat hierin gebruikt wordt zodat we de repo kunnen clonen?
echo "Configuring SSH for GitLab access..."
chmod 600 /home/$USER/.ssh/id_rsa
ssh-keyscan gitlab.com >> /home/$USER/.ssh/known_hosts

# 5)
echo "Cloning Git repository..."
REPO_SSH_URL="git@gitlab.com:kdg-ti/integratieproject-1/202425/11_noname-2/development.git"
CLONE_DIR="/home/$USER/dotnet"
git clone "$REPO_SSH_URL" "$CLONE_DIR"

# 6)
echo "Building the .NET application..."
cd "$CLONE_DIR"
dotnet publish --configuration Release

# 7)
echo "Starten van de .NET applicatie..."
cd "$CLONE_DIR/bin/Release/net8.0/publish/UI-MVC"
#TODO: HTTPS voorzien vanuit Kestrel mogelijks of andere oplossing voor HTTPS?
dotnet UI-MVC.dll --urls "http://0.0.0.0:5000"
echo "Startup script voltooid"