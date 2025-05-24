#!/bin/bash
set -euo pipefail

source ./helpers.sh

BASHRC="${HOME}/.bashrc"
GCLOUD_INSTALL_DIR="${HOME}/google-cloud-sdk"
PATH_LINE="export PATH='$HOME/google-cloud-sdk/bin:$PATH'"

# Functie die checkt of er een lokale Google Cloud installatie aanwezig is of niet
check_gcloud_installation() {
    if command -v gcloud &>/dev/null; then
        echo "Google Cloud CLI already installed at $(command -v gcloud)"
        return
    else
        echo "Google Cloud CLI not found. Installing..."
        ensure_command curl curl
        ensure_command tar tar
        echo "Downloading CLI..."
        TMP_ARCHIVE="$(mktemp --tmpdir gcloud-XXXXX.tar.gz)"
        curl -fsSL https://dl.google.com/dl/cloudsdk/channels/rapid/downloads/google-cloud-cli-linux-x86_64.tar.gz -o "${TMP_ARCHIVE}"
        
        echo "Extracting to ${GCLOUD_INSTALL_DIR}"
        mkdir -p "${GCLOUD_INSTALL_DIR}"
        tar -xzf "${TMP_ARCHIVE}" -C "${GCLOUD_INSTALL_DIR}" --strip-components=1

        echo "Running install script..."
        "${GCLOUD_INSTALL_DIR}/install.sh" --usage-reporting=false --path-update=false

        echo "Performing final cleanup"
        rm -f "${TMP_ARCHIVE}"

        if ! grep -Fxq "${PATH_LINE}" "${BASHRC}"; then
            echo "" >> "${BASHRC}"
            echo "# Add Google Cloud SDK to PATH" >> "${BASHRC}"
            echo "${PATH_LINE}" >> "${BASHRC}"
            echo "  • Added SDK path to ${BASHRC}."
        else
            echo "  • SDK path already exists in ${BASHRC}."
        fi

        echo "Launching browser for Google Cloud auth..."

        export PATH="${GCLOUD_INSTALL_DIR}/bin:${PATH}"
        gcloud auth login

        echo "Install complete! A reference to gcloud was added in .bashrc for further calls to the Google Cloud CLI."
        echo "Run this script again in a new terminal window (or refresh your current terminal window) to start deploying!"
        exit 0
    fi
}