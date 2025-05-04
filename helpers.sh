#!/bin/bash

ensure_command() {
    local cmd=$1 pkg=$2
    if ! command -v "${cmd}" &>/dev/null; then
        echo "${cmd} not found, installing ${pkg}"
        sudo apt-get update -qq
        sudo apt-get install -y "${pkg}"
    fi
}

# TODO: deze functie gebruiken om betere error afhandeling te kunnen implementeren (important voor production readiness)
check_resource_exists() {
    local resource_type=$1
    local resource_name=$2
    local region=$3

    local command="gcloud $resource_type describe $resource_name"
    if [[ -n "$region" ]]; then
        command+=" --region=$region"
    elif [[ $resource_type == *"storage"* ]]; then
        # For storage buckets, no need to specify global
        :
    else
        # For other resources, add --global
        command+=" --global"
    fi

    gcloud_output=$(eval "$command" 2>&1)

    if [[ $gcloud_output == *"was not found"* ]]; then
        echo -e "\e[32mCreating resource '$resource_name'...\e[0m"
        return 0  
    elif [[ $gcloud_output == *"ERROR"* ]]; then
        echo -e "\e[31mAn error occurred while checking the existence of '$resource_name': $gcloud_output\e[0m"
        return 2  
    else
        echo -e "\e[33mResource $resource_name already exists\e[0m"  
        return 1
    fi
}

handle_error() {
    echo "Error: $1"
    exit 1
}