#!/bin/bash
# Dump the TaskFlow database and upload it to S3.
# Run by cron every night (see the guide); also safe to run by hand:
#   sudo /opt/taskflow/deploy/ec2/backup-to-s3.sh
set -euo pipefail
# cron runs with a minimal PATH; the AWS CLI is a snap in /snap/bin
export PATH=/snap/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

APP_DIR=/opt/taskflow
cd "$APP_DIR"

# Read POSTGRES_USER, POSTGRES_DB and BACKUP_BUCKET from the server's env file
set -a
. ./.env.prod
set +a

STAMP=$(date -u +%Y-%m-%dT%H%MZ)
FILE=$(mktemp /tmp/taskflow-XXXXXX.dump)
trap 'rm -f "$FILE"' EXIT

# Custom format = compressed, and pg_restore can restore single tables from it
docker compose -f docker-compose.prod.yml --env-file .env.prod exec -T postgres \
  pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" --format=custom > "$FILE"

# Fail loudly on an empty dump instead of uploading nothing
if [ ! -s "$FILE" ]; then
  echo "Backup failed: dump is empty" >&2
  exit 1
fi

# Uploads with the EC2 instance role's temporary credentials (no keys on the server)
aws s3 cp "$FILE" "s3://${BACKUP_BUCKET}/postgres/taskflow-${STAMP}.dump" --only-show-errors

echo "Backup uploaded: s3://${BACKUP_BUCKET}/postgres/taskflow-${STAMP}.dump"
