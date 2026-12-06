#!/usr/bin/env bash
# Ежедневная резервная копия Alpha Prime: база (клиенты бота, партнёры, начисления), .env с ключами, прогресс «Мира Августины».
# Архив шифруется паролем BACKUP_PASSWORD, хранится 14 дней в ~/backups и отправляется в Telegram (BACKUP_CHAT_ID).
# Запуск вручную: bash ~/alphaprime/deploy/backup.sh   (cron ставит deploy/setup.sh — каждый день в 03:30)
set -euo pipefail
cd "$(dirname "$0")/.."
val() { grep -E "^$1=" .env | tail -1 | cut -d= -f2-; }
BOT_TOKEN=$(val BOT_TOKEN); BACKUP_CHAT_ID=$(val BACKUP_CHAT_ID); export BACKUP_PASSWORD=$(val BACKUP_PASSWORD)
[ -n "$BACKUP_PASSWORD" ] || { echo "Нет BACKUP_PASSWORD в .env — копия не сделана"; exit 1; }
D=$(date +%F_%H%M); DIR="$HOME/backups"; mkdir -p "$DIR"; T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
docker compose exec -T db pg_dump -U alphaprime --clean --if-exists alphaprime | gzip > "$T/db.sql.gz"
cp .env "$T/env.txt"
files="db.sql.gz env.txt"
if docker compose cp kids-api:/data/kids.db "$T/kids.db" >/dev/null 2>&1; then files="$files kids.db"; fi
tar czf "$T/all.tgz" -C "$T" $files
OUT="$DIR/alphaprime-$D.tgz.enc"
openssl enc -aes-256-cbc -pbkdf2 -salt -in "$T/all.tgz" -out "$OUT" -pass env:BACKUP_PASSWORD
find "$DIR" -name 'alphaprime-*.tgz.enc' -mtime +14 -delete
SIZE=$(du -k "$OUT" | cut -f1)
echo "✓ Копия: $OUT (${SIZE} КБ)"
if [ -n "$BACKUP_CHAT_ID" ] && [ -n "$BOT_TOKEN" ]; then
  if [ "$SIZE" -lt 49000 ]; then
    curl -sS -o /dev/null -w "Telegram: %{http_code}\n" -F chat_id="$BACKUP_CHAT_ID" -F document=@"$OUT" \
      -F caption="🗄 Резервная копия Alpha Prime $D. Восстановить: bash deploy/restore.sh файл" \
      "https://api.telegram.org/bot$BOT_TOKEN/sendDocument"
  else
    curl -sS -o /dev/null -F chat_id="$BACKUP_CHAT_ID" -F text="⚠️ Резервная копия $D больше 50 МБ — лежит только на сервере в ~/backups" \
      "https://api.telegram.org/bot$BOT_TOKEN/sendMessage"
  fi
fi
