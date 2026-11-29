#!/usr/bin/env bash
# Запуск old-phone-hub в фоне с удержанием wake-lock.
set -euo pipefail
HUB_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$HUB_DIR"

termux-wake-lock 2>/dev/null || true

if pgrep -f "server/hub.py" >/dev/null 2>&1; then
  echo "Хаб уже запущен (PID $(pgrep -f 'server/hub.py' | head -1))."
  exit 0
fi

echo "Запуск old-phone-hub… лог: $HUB_DIR/hub.log"
nohup python "$HUB_DIR/server/hub.py" >> "$HUB_DIR/hub.log" 2>&1 &
echo "PID: $!"
IP=$(termux-wifi-connectioninfo 2>/dev/null | grep -o '"ip": *"[^"]*"' | head -1 | grep -o '[0-9.]\+' || true)
if [ -n "$IP" ]; then
  echo "Откройте в браузере: http://$IP:8080"
else
  echo "Откройте в браузере: http://<IP-телефона>:8080"
fi
