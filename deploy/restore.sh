#!/usr/bin/env bash
# Восстановление из резервной копии: bash ~/alphaprime/deploy/restore.sh alphaprime-ДАТА.tgz.enc
# Спросит пароль резервных копий. Вернёт базу, прогресс «Мира Августины», а если .env ещё нет — и все ключи.
set -euo pipefail
cd "$(dirname "$0")/.."
F=${1:?укажите файл копии, например ~/alphaprime-2026-12-07_0330.tgz.enc}
read -r -s -p "Пароль резервных копий: " BACKUP_PASSWORD; echo; export BACKUP_PASSWORD
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
openssl enc -d -aes-256-cbc -pbkdf2 -in "$F" -out "$T/all.tgz" -pass env:BACKUP_PASSWORD || { echo "Неверный пароль или файл"; exit 1; }
tar xzf "$T/all.tgz" -C "$T"
if [ ! -f .env ]; then umask 077; cp "$T/env.txt" .env; echo "✓ .env (все ключи) восстановлен"; else echo "• .env уже есть — оставляю как есть (старый лежит в копии)"; fi
docker compose up -d db; sleep 8
gunzip -c "$T/db.sql.gz" | docker compose exec -T db psql -q -U alphaprime alphaprime >/dev/null
echo "✓ База восстановлена"
docker compose up -d --build
if [ -f "$T/kids.db" ]; then docker compose cp "$T/kids.db" kids-api:/data/kids.db && docker compose restart kids-api >/dev/null && echo "✓ «Мир Августины» восстановлен"; fi
echo "Готово."
