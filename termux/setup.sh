#!/usr/bin/env bash
# Бутстрап old-phone-hub. Запускать внутри Termux на телефоне:
#   bash ~/old-phone/termux/setup.sh
set -euo pipefail

if ! command -v termux-info >/dev/null 2>&1; then
  echo "Этот скрипт нужно запускать внутри Termux на Android-телефоне." >&2
  exit 1
fi

HUB_DIR="$(cd "$(dirname "$0")/.." && pwd)"
echo "Каталог хаба: $HUB_DIR"

echo "Обновляем пакеты и ставим python + termux-api…"
pkg update -y
pkg install -y python termux-api

# Автозапуск через Termux:Boot
BOOT_DIR="$HOME/.termux/boot"
mkdir -p "$BOOT_DIR"
BOOT_SCRIPT="$BOOT_DIR/old-phone-hub.sh"
cat > "$BOOT_SCRIPT" <<EOF
#!/usr/bin/env bash
# Автозапуск old-phone-hub. Создаётся setup.sh — вручную не редактировать.
termux-wake-lock 2>/dev/null || true
cd "$HUB_DIR" || exit 1
nohup python "$HUB_DIR/server/hub.py" >> "$HUB_DIR/hub.log" 2>&1 &
EOF
chmod +x "$BOOT_SCRIPT"

echo
echo "=== Готово ==="
echo "Запустить прямо сейчас:  bash $HUB_DIR/termux/run.sh"
echo "Остановить:              bash $HUB_DIR/termux/stop.sh"
echo "Лог:                     tail -f $HUB_DIR/hub.log"
echo
echo "Для автозапуска при включении:"
echo "  1) Установите Termux:Boot из F-Droid (не из Play Store)."
echo "  2) Запустите Termux:Boot один раз и дайте ему разрешение."
echo "  3) Скрипт автозапуска уже создан: $BOOT_SCRIPT"
