#!/bin/bash

# Helper functie om te bepalen of je een commando dat nodig is voor de deployment al dan niet geinstalleerd hebt, en installeert deze automatisch
ensure_command() {
    local cmd=$1 pkg=$2
    if ! command -v "${cmd}" &>/dev/null; then
        echo "${cmd} not found, installing ${pkg}"
        sudo apt-get update -qq
        sudo apt-get install -y "${pkg}"
    fi
}

# Error handling functie: print gewoon de error en exit met exit code 1
handle_error() {
    echo "Error: $1"
    exit 1
}