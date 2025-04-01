#!/bin/bash

echo "Updating packages and installing necessary tools..."
sudo apt-get update
sudo apt-get install -y apt-transport-https ca-certificates curl gnupg unzip

echo "Toevoegen van Microsoft package repository en installeren van .NET runtime..."
curl https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor > microsoft.gpg
sudo install -o root -g root -m 644 microsoft.gpg /etc/apt/trusted.gpg.d/microsoft.gpg
rm microsoft.gpg
echo "deb [arch=amd64] https://packages.microsoft.com/repos/microsoft-debian-bookworm-prod bookworm main" | sudo tee /etc/apt/sources.list.d/microsoft-prod.list
sudo apt-get update
sudo apt-get install -y aspnetcore-runtime-8.0

echo "Configureren van iptables..."
sudo iptables -t nat -A PREROUTING -p tcp --dport 80 -j REDIRECT --to-port 5000
sudo iptables -t nat -A PREROUTING -p tcp --dport 443 -j REDIRECT --to-port 5001

echo "Startup script voltooid"