#!/usr/bin/env bash
# Первичная настройка сервера Alpha Prime. Запуск:  bash ~/alphaprime/deploy/setup.sh
# Можно запускать повторно — существующий .env не перезаписывается без вашего согласия.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "=== Alpha Prime: настройка сервера ==="

# 1. Docker
if ! command -v docker >/dev/null 2>&1; then
  echo "→ Устанавливаю Docker (1–2 минуты)…"
  curl -fsSL https://get.docker.com | sh >/dev/null
fi
echo "✓ Docker установлен"

# 2. Файрвол: только SSH, HTTP и HTTPS
if command -v ufw >/dev/null 2>&1; then
  ufw allow 22/tcp >/dev/null; ufw allow 80/tcp >/dev/null; ufw allow 443/tcp >/dev/null
  ufw --force enable >/dev/null
  echo "✓ Файрвол настроен"
fi

# 3. Файл настроек .env
write_env=yes
if [ -f .env ]; then
  read -r -p "Файл .env уже есть. Создать заново? (y/N) " ans
  [ "${ans:-n}" = "y" ] || write_env=no
fi

if [ "$write_env" = "yes" ]; then
  echo
  echo "Вставьте значения (в Web Console вставка — Ctrl+Shift+V или правая кнопка мыши)."
  read -r -p "Домен приложения [app.alpha-prime.group]: " DOMAIN; DOMAIN=${DOMAIN:-app.alpha-prime.group}
  while true; do
    read -r -p "Токен бота от @BotFather: " BOT_TOKEN; BOT_TOKEN=$(echo "$BOT_TOKEN" | tr -d '[:space:]')
    echo "$BOT_TOKEN" | grep -Eq '^[0-9]+:[A-Za-z0-9_-]{30,}$' && break
    echo "Это не похоже на токен (вид 1234567890:AAH...) — вставьте ещё раз."
  done
  read -r -p "Имя бота без @ (например AlphaPrimeBot): " BOT_USERNAME; BOT_USERNAME=${BOT_USERNAME#@}
  while true; do
    read -r -p "Токен Kommo (долгосрочный): " KOMMO_TOKEN; KOMMO_TOKEN=$(echo "$KOMMO_TOKEN" | tr -d '[:space:]')
    [ ${#KOMMO_TOKEN} -ge 50 ] && break
    echo "Токен пустой или слишком короткий — вставьте ещё раз (правая кнопка мыши → Paste)."
  done
  read -r -p "Адрес Kommo [https://baliprimeconsalting.kommo.com]: " KOMMO_BASE_URL; KOMMO_BASE_URL=${KOMMO_BASE_URL:-https://baliprimeconsalting.kommo.com}
  while true; do
    read -r -s -p "Придумайте пароль для админки (от 10 символов): " ADMIN_PASSWORD; echo
    [ ${#ADMIN_PASSWORD} -ge 10 ] && break
    echo "Слишком короткий, попробуйте ещё раз."
  done
  read -r -p "Ключ Anthropic API для ИИ (можно пусто): " ANTHROPIC_API_KEY
  read -r -p "ID группы менеджеров (можно пусто — узнать: /chatid в группе): " MANAGERS_CHAT_ID
  if [ -n "$MANAGERS_CHAT_ID" ] && ! echo "$MANAGERS_CHAT_ID" | grep -Eq '^-?[0-9]+$'; then
    echo "Нужен номер (цифры) — оставляю пустым, впишем позже."; MANAGERS_CHAT_ID=""
  fi
  while true; do
    read -r -s -p "Придумайте пароль для резервных копий и ЗАПИШИТЕ его (от 10 символов): " BACKUP_PASSWORD; echo
    [ ${#BACKUP_PASSWORD} -ge 10 ] && break
    echo "Слишком короткий, попробуйте ещё раз."
  done
  read -r -p "Ваш личный Telegram ID для копий (можно пусто — узнать: /chatid в личке с ботом): " BACKUP_CHAT_ID
  if [ -n "$BACKUP_CHAT_ID" ] && ! echo "$BACKUP_CHAT_ID" | grep -Eq '^-?[0-9]+$'; then
    echo "Нужен номер (цифры), а не @ник — оставляю пустым, впишем позже."; BACKUP_CHAT_ID=""
  fi
  read -r -p "Telegram компании для связи, ник без @ (можно пусто): " COMPANY_TELEGRAM; COMPANY_TELEGRAM=${COMPANY_TELEGRAM#@}
  read -r -p "Instagram компании, ник без @ (можно пусто): " COMPANY_INSTAGRAM; COMPANY_INSTAGRAM=${COMPANY_INSTAGRAM#@}

  umask 077
  cat > .env <<EOF
APP_DOMAIN=$DOMAIN
PUBLIC_URL=https://$DOMAIN
SECRET_KEY=$(openssl rand -hex 32)
POSTGRES_PASSWORD=$(openssl rand -hex 16)
ADMIN_PASSWORD=$ADMIN_PASSWORD
BOT_TOKEN=$BOT_TOKEN
BOT_USERNAME=$BOT_USERNAME
KOMMO_BASE_URL=$KOMMO_BASE_URL
KOMMO_TOKEN=$KOMMO_TOKEN
KOMMO_MOCK=false
COMPANY_WHATSAPP=6281519845777
COMPANY_TELEGRAM=$COMPANY_TELEGRAM
COMPANY_INSTAGRAM=$COMPANY_INSTAGRAM
DEV_MODE=false
ANTHROPIC_API_KEY=$ANTHROPIC_API_KEY
MANAGERS_CHAT_ID=$MANAGERS_CHAT_ID
BACKUP_PASSWORD=$BACKUP_PASSWORD
BACKUP_CHAT_ID=$BACKUP_CHAT_ID
EOF
  chmod 600 .env
  echo "✓ Настройки сохранены в .env (доступ только у администратора сервера)"
fi

# 4. Резервная копия каждый день в 03:30 (база + .env + «Мир Августины» → ~/backups и в Telegram)
CRON_OLD=$(crontab -l 2>/dev/null | grep -v 'deploy/backup.sh' || true)
printf '%s\n%s\n' "$CRON_OLD" "30 3 * * * cd $PWD && bash deploy/backup.sh >> $HOME/backups.log 2>&1" | sed '/^$/d' | crontab -
echo "✓ Ежедневная резервная копия включена (03:30)"

# 5. Запуск
echo "→ Собираю и запускаю приложение (первый раз 3–5 минут)…"
docker compose up -d --build
echo
docker compose ps
DOMAIN=$(grep '^APP_DOMAIN=' .env | cut -d= -f2)
IP=$(curl -fsS -4 https://api.ipify.org 2>/dev/null || echo "?")
echo
echo "=== Готово ==="
echo "Админка:      https://$DOMAIN/admin"
echo "IP сервера:   $IP  (DNS-запись A «app» должна указывать сюда)"
echo "Если сайт ещё не открывается — подождите, пока обновится DNS: сертификат HTTPS выпустится сам."
echo
echo "Сделать копию прямо сейчас:  bash ~/alphaprime/deploy/backup.sh"
echo
echo "Проверка полей Kommo (пришлите результат разработчику):"
echo "   cd ~/alphaprime && docker compose exec api python -m app.kommo.inspect"
