#!/bin/bash

CUSTOM_DB_PASSWORD=""
AUTO_GEN=true

usage() {
  cat <<EOF
  Usage: $0 [-p PASSWORD] [-h]

    -p, --password   Specify your own DB password (instead of random, optional)
    -h, --help       Show this help message
EOF
exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -p|--password)
      if [[ -n "${2-}" ]]; then
        CUSTOM_DB_PASSWORD="$2"
        AUTO_GEN=false
        shift 2
      else
        echo "Error: --password requires an argument."
        usage
      fi
      ;;
    -h|--help)
      usage
      ;;
    *)
      echo "Unknown option: $1"
      usage
      ;;
  esac
done
### START_DEPLOYMENT SCRIPT
# First source the extra files, such as config.sh, for extra methods + configured variables

set -o allexport
source ./.env
set +o allexport

# Source all helper files (these function as 'libraries' essentially)
source ./backend.sh
source ./bucket.sh
source ./certificates.sh
source ./cloudflare.sh
source ./config.sh
source ./database_setup.sh
source ./dns.sh
source ./firewall.sh
source ./gcloud.sh
source ./helpers.sh
source ./initial_setup.sh
source ./instance_setup.sh
source ./networking.sh
source ./redis.sh
source ./teamname.sh

main() {
  echo "Starting deployment..."

  show_creators

  check_prerequisites

  check_gcloud_installation
  create_project
  link_billing
  enable_apis
  create_bucket_service_account
  create_env_secret
  setup_private_ip_peering
  create_redis_datastore
  extract_redis_info
  store_redis_secret
  create_bucket
  create_database_instance

  wait_for_sql_ip
  create_db_password_secret
  create_database_in_instance

  create_instance_template
  create_managed_instance_group

  configure_autoscaling
  configure_http_https_firewall_rule
  create_reserved_ip

  ensure_dns_zone
  create_dns_authorization
  update_cloudflare_dns_challenge
  create_ssl_certificate

  create_certificate_map
  create_certificate_map_entry

  create_health_check
  set_named_port

  create_backend
  create_http_proxy
  configure_http_forwarding_rule
  create_https_proxy
  configure_https_forwarding_rule


  # call it for both base and wildcard:
  for NAME in "$RECORD_BASE" "$RECORD_WILDCARD"; do
    update_cloudflare_dns "${NAME}" "${LB_IP}"
  done

  echo "Deployment completed! Certificate Manager might still be pending for a while until the certificate gets verified. This can take upwards of 20 minutes."
  echo "View the website at https://citizenpanel.net"
}

main