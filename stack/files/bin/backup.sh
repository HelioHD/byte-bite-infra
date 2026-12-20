#!/usr/bin/env bash
source /opt/bytebite/bin/lib.sh

stamp=$(date -u +%Y-%m-%dT%H%M%SZ)
workDir=$(mktemp -d)
trap 'rm -rf "$workDir"' EXIT

compose exec -T postgres pg_dump -U bytebite -d bytebite -Fc > "$workDir/bytebite.dump"
tar -C "$DATA_DIR" -czf "$workDir/photos.tar.gz" photos

for name in bytebite.dump photos.tar.gz; do
  /opt/oci-cli/bin/oci os object put --region "$REGION" --namespace "$OS_NAMESPACE" \
    --bucket-name "$BACKUP_BUCKET" --name "$stamp/$name" --file "$workDir/$name"
done
