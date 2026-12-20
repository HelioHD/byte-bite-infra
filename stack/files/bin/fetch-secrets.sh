#!/usr/bin/env bash
source /opt/bytebite/bin/lib.sh
umask 077

postgresPassword=$(readSecret "$SECRET_POSTGRES_PASSWORD")
adminSetupToken=$(readSecret "$SECRET_ADMIN_SETUP_TOKEN")
[ -n "$postgresPassword" ] && [ -n "$adminSetupToken" ] || { echo "empty secret from Vault" >&2; exit 1; }

printf 'POSTGRES_PASSWORD=%s\n' "$postgresPassword" > /run/bytebite/postgres.env
printf 'DATABASE_URL=postgres://bytebite:%s@postgres:5432/bytebite\nADMIN_SETUP_TOKEN=%s\n' \
  "$postgresPassword" "$adminSetupToken" > /run/bytebite/api.env
