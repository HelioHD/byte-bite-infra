set -euo pipefail

source /etc/bytebite/bytebite.conf
export OCI_CLI_AUTH=instance_principal

readSecret() {
  /opt/oci-cli/bin/oci secrets secret-bundle get --region "$REGION" --secret-id "$1" \
    --query 'data."secret-bundle-content".content' --raw-output | base64 -d
}

compose() {
  docker compose --env-file /etc/bytebite/bytebite.conf -f /opt/bytebite/compose.yaml "$@"
}
