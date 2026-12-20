#!/usr/bin/env bash
source /opt/bytebite/bin/lib.sh

token=$(readSecret "$SECRET_DUCKDNS_TOKEN")
# The token goes through curl's stdin config, not argv, so it never shows up in ps.
response=$(curl -fsS --max-time 20 -K - <<<"url = \"https://www.duckdns.org/update?domains=${DUCKDNS_SUBDOMAIN}&token=${token}&ip=\"")
[ "$response" = "OK" ] || { echo "duckdns update failed: $response" >&2; exit 1; }
