#!/usr/bin/env bash
# Остановка old-phone-hub.
set -euo pipefail
PIDS=$(pgrep -f "server/hub.py" || true)
if [ -z "$PIDS" ]; then
  echo "Хаб не запущен."
  exit 0
fi
echo "Останавливаю: $PIDS"
kill $PIDS 2>/dev/null || true
sleep 1
# принудительно, если ещё живы
pkill -f "server/hub.py" 2>/dev/null || true
echo "Готово."
