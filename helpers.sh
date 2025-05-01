#!/bin/bash

ensure_command() {
    local cmd=$1 pkg=$2
    if ! command -v "${cmd}" &>/dev/null; then
        echo "${cmd} not found, installing ${pkg}"
        sudo apt-get update -qq
        sudo apt-get install -y "${pkg}"
    fi
}