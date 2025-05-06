#!/bin/bash
set -euxo pipefail

# load PROJECT_ID, ZONE, INSTANCE_GROUP_NAME, etc.
source ./config.sh

echo "Starting rolling restart of MIG '$INSTANCE_GROUP_NAME' in zone '$ZONE'…"

gcloud compute instance-groups managed rolling-action restart "$INSTANCE_GROUP_NAME" \
    --zone="$ZONE" \

echo "Rolling restart kicked off. Each VM will reboot (running startup.sh) and pull the latest 'main'. The reboot can take a few minutes to complete fully."
