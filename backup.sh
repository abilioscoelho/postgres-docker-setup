#!/bin/bash
# Backup diário com retenção de 7 dias.
# Agende no crontab do HOST, por exemplo:
#   0 3 * * * /caminho/para/postgres-prod/backup.sh >> /var/log/pg_backup.log 2>&1
set -euo pipefail

cd "$(dirname "$0")"
source .env

TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_FILE="backups/${POSTGRES_DB}_${TIMESTAMP}.sql.gz"

docker exec postgres_prod pg_dump -U "${POSTGRES_SUPERUSER}" -d "${POSTGRES_DB}" \
    | gzip > "${BACKUP_FILE}"

echo "Backup criado: ${BACKUP_FILE}"

# Remove backups com mais de 7 dias
find backups/ -name "*.sql.gz" -mtime +7 -delete

echo "Backups antigos (>7 dias) removidos."
