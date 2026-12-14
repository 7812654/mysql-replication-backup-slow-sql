#!/bin/bash
set -euo pipefail

DB_USER="root"
DB_PASS="Root@2024!"
DB_NAME="repl_test"
BACKUP_DIR="/opt/mysql-backup/dumps"
DATE=$(date +%F_%H%M%S)
BACKUP_FILE="${BACKUP_DIR}/${DB_NAME}_${DATE}.sql.gz"
LOG_FILE="${BACKUP_DIR}/backup.log"
RETENTION_DAYS=7

mkdir -p "$BACKUP_DIR"

mysqldump -u"$DB_USER" -p"$DB_PASS" \
  --single-transaction \
  --quick \
  --set-gtid-purged=OFF \
  --routines --triggers --events \
  "$DB_NAME" | gzip > "$BACKUP_FILE"

if [ ! -s "$BACKUP_FILE" ]; then
  echo "[$(date '+%F %T')] FAIL: backup empty: $BACKUP_FILE" >> "$LOG_FILE"
  exit 1
fi

if ! gzip -t "$BACKUP_FILE"; then
  echo "[$(date '+%F %T')] FAIL: gzip check failed: $BACKUP_FILE" >> "$LOG_FILE"
  exit 1
fi

echo "[$(date '+%F %T')] OK: $BACKUP_FILE ($(du -h "$BACKUP_FILE" | cut -f1))" >> "$LOG_FILE"

find "$BACKUP_DIR" -name "${DB_NAME}_*.sql.gz" -type f -mtime +${RETENTION_DAYS} -delete
