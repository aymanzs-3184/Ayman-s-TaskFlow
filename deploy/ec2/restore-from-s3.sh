#!/bin/bash
# Restore the TaskFlow database from a backup in S3. REPLACES the current data.
#   sudo /opt/taskflow/deploy/ec2/restore-from-s3.sh                    # newest backup
#   sudo /opt/taskflow/deploy/ec2/restore-from-s3.sh taskflow-2026-12-07T1600Z.dump
# Practise this once: a backup you have never restored is not a backup.
set -euo pipefail
# cron runs with a minimal PATH; the AWS CLI is a snap in /snap/bin
export PATH=/snap/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

APP_DIR=/opt/taskflow
cd "$APP_DIR"
set -a
. ./.env.prod
set +a

COMPOSE=(docker compose -f docker-compose.prod.yml --env-file .env.prod)

NAME=${1:-$(aws s3 ls "s3://${BACKUP_BUCKET}/postgres/" | sort | tail -n 1 | awk '{print $4}')}
if [ -z "$NAME" ]; then
  echo "No backups found in s3://${BACKUP_BUCKET}/postgres/" >&2
  exit 1
fi

read -r -p "Replace the current database with ${NAME}? Type yes: " ANSWER
[ "$ANSWER" = "yes" ] || { echo "Cancelled"; exit 1; }

FILE=$(mktemp /tmp/taskflow-XXXXXX.dump)
trap 'rm -f "$FILE"' EXIT
aws s3 cp "s3://${BACKUP_BUCKET}/postgres/${NAME}" "$FILE" --only-show-errors

# Stop the API so nothing writes during the restore, then restore and start it again
"${COMPOSE[@]}" stop api
"${COMPOSE[@]}" exec -T postgres \
  pg_restore -U "$POSTGRES_USER" -d "$POSTGRES_DB" --clean --if-exists --no-owner < "$FILE"
"${COMPOSE[@]}" start api

echo "Restored ${NAME}"
