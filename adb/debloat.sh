#!/usr/bin/env bash
# debloat.sh — безопасное удаление/отключение мусора производителя через ADB.
#
# Принцип: "adb shell pm uninstall --user 0 <pkg>" убирает системное
# приложение ТОЛЬКО для текущего пользователя, не трогая системный раздел.
# Это полностью обратимо (сброс до заводских или `pm install-existing`).
#
# Использование:
#   bash adb/debloat.sh                 # dry-run: показывает, что будет удалено
#   bash adb/debloat.sh --apply         # реально удаляет (по бренду из телефона)
#   bash adb/debloat.sh --brand samsung --apply
#   bash adb/debloat.sh --brand xiaomi --aggressive --apply
#   bash adb/debloat.sh --all --apply   # удалить ВЕСЬ мусор (все бренды, включая caution)
#   bash adb/debloat.sh --list          # только вывести список пакетов
#
# Опасные (caution) пакеты по умолчанию ПРОПУСКАЮТСЯ; нужен --aggressive.
set -uo pipefail

ADB="${ADB:-adb}"
DRY_RUN=1
AGGRESSIVE=0
LIST_ONLY=0
BRAND=""

usage() {
  grep '^#' "$0" | sed 's/^# \{0,1\}//'
}

while [ $# -gt 0 ]; do
  case "$1" in
    --apply)      DRY_RUN=0 ;;
    --aggressive) AGGRESSIVE=1 ;;
    --all)        BRAND="all"; AGGRESSIVE=1 ;;
    --list)       LIST_ONLY=1 ;;
    --brand)      BRAND="$2"; shift ;;
    -h|--help)    usage; exit 0 ;;
    *) echo "Неизвестный аргумент: $1" >&2; usage; exit 1 ;;
  esac
  shift
done

# --- проверка окружения (только если не --list) ---
if [ "$LIST_ONLY" -eq 0 ]; then
  if ! command -v "$ADB" >/dev/null 2>&1; then
    echo "Ошибка: '$ADB' не найден." >&2
    echo "Установите Android Platform Tools (https://developer.android.com/tools/releases/platform-tools)" >&2
    echo "и либо добавьте папку в PATH, либо укажите путь к adb явно:" >&2
    echo "    ADB=/c/platform-tools/adb bash adb/debloat.sh --all --apply" >&2
    exit 1
  fi
  if ! "$ADB" get-state >/dev/null 2>&1; then
    echo "Ошибка: нет подключённого/авторизованного устройства." >&2
    echo "Включите 'Отладку по USB' в меню разработчика и авторизуйте компьютер." >&2
    exit 1
  fi
  DEVICE=$("$ADB" shell getprop ro.product.model 2>/dev/null | tr -d '\r')
  echo "Устройство: ${DEVICE:-неизвестно}"
fi

installed() {
  "$ADB" shell pm list packages 2>/dev/null | grep -qx "package:$1"
}

remove_one() {
  local pkg="$1" risk="$2" label="$3"
  if [ "$risk" = "caution" ] && [ "$AGGRESSIVE" -eq 0 ]; then
    echo "  [skip/CAUTION] $pkg  ($label)"
    return
  fi
  if ! installed "$pkg"; then
    echo "  [absent]       $pkg"
    return
  fi
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "  [dry-run]      удалить $pkg  ($label)"
    return
  fi
  if "$ADB" shell pm uninstall --user 0 "$pkg" >/dev/null 2>&1; then
    echo "  [removed]      $pkg"
  elif "$ADB" shell pm disable-user "$pkg" >/dev/null 2>&1; then
    echo "  [disabled]     $pkg (uninstall не удался -> отключено)"
  else
    echo "  [FAILED]       $pkg"
  fi
}

process_brand() {
  local name="$1"; shift
  echo "== $name =="
  local IFS='|'
  local entry pkg risk label
  for entry in "$@"; do
    read -r pkg risk label <<< "$entry"
    if [ "$LIST_ONLY" -eq 1 ]; then
      echo "  $risk  $pkg  ($label)"
    else
      remove_one "$pkg" "$risk" "$label"
    fi
  done
  echo
}

# ----------------------------------------------------------------------------
# СПИСКИ ПАКЕТОВ: "package|risk|описание"  (risk: safe | caution)
# ----------------------------------------------------------------------------

SAMSUNG=(
  "com.samsung.bixby.agent|safe|Bixby"
  "com.samsung.bixby.wakeup|safe|Bixby wakeup"
  "com.samsung.android.app.spage|safe|Bixby主页"
  "com.samsung.android.bixby.service|safe|Bixby service"
  "com.samsung.android.visionintelligence|safe|Vision Intelligence"
  "com.samsung.android.app.camera.sticker|safe|Camera stickers"
  "com.samsung.android.stickercenter|safe|Sticker Center"
  "com.samsung.android.arzone|safe|AR Zone"
  "com.samsung.android.ardrawing|safe|AR Drawing"
  "com.samsung.android.game.gamehome|safe|Game Home"
  "com.samsung.android.game.gamehub|safe|Game Hub"
  "com.samsung.android.game.gametools|safe|Game Tools"
  "com.samsung.android.game.gameservice|safe|Game Service"
  "com.samsung.android.app.tips|safe|Tips"
  "com.samsung.android.app.watchmanager|safe|Galaxy Wearable"
  "flipboard.boxer|safe|Upday/Flipboard"
  "com.samsung.android.app.flashbar|safe|Edge panels"
  "com.sec.android.app.sbrowser|safe|Samsung Internet"
  "com.samsung.android.email.provider|safe|Email"
  "com.samsung.android.app.memo|safe|Memo (если не нужно)"
  "com.samsung.android.samsungpass|caution|Samsung Pass (сломает биометрию в части приложений)"
  "com.samsung.android.samsungpassautofill|caution|Samsung Pass Autofill"
  "com.samsung.android.fmm|caution|Find My Mobile"
  "com.sec.android.daemonapp|caution|Weather daemon (сломает виджет погоды)"
)

XIAOMI=(
  "com.miui.analytics|safe|MIUI Analytics"
  "com.miui.bugreport|safe|Bugreport"
  "com.miui.player|safe|Music"
  "com.miui.video|safe|Mi Video"
  "com.miui.android.fashiongallery|safe|Fashion Gallery"
  "com.miui.cleanmaster|safe|Cleaner (реклама)"
  "com.miui.securitycenter|caution|Security Center (часть системы)"
  "com.miui.securityadd|caution|Security add-on"
  "com.xiaomi.discover|safe|GetApps"
  "com.xiaomi.mipicks|safe|Mi Picks"
  "com.xiaomi.mimusic2|safe|Mi Music"
  "com.miui.hybrid|safe|Mi Browser"
  "com.android.browser|safe|Browser (Mi)"
  "com.xiaomi.gamecenter|safe|Game Center"
  "com.xiaomi.globalpersonalassistant|safe|Xiaomi AI"
  "com.xiaomi.joyose|safe|Joyose (ads/perf)"
  "com.xiaomi.globalTrendNews|safe|News"
  "com.miui.catcher|safe|Feedback"
  "com.miui.userguide|safe|User Guide"
  "com.miui.miwallpaper|safe|MI Wallpaper"
  "com.miui.systemAdSolution|safe|mSa (рекламный фреймворк)"
  "com.xiaomi.micloud.sdk|caution|Mi Cloud"
  "com.xiaomi.account|caution|Xiaomi Account"
  "com.xiaomi.simactivate|caution|SIM Activate"
  # HyperOS-специфичный мусор (13T / 13T Pro / Redmi на HyperOS)
  "com.xiaomi.mi_connect_service|safe|Mi Connect Service"
  "com.xiaomi.miplay_client|safe|Mi Play"
  "com.xiaomi.aiasst.vision|safe|Xiaomi AI Vision"
  "com.miui.personalassistant|safe|Personal Assistant"
  "com.xiaomi.micoach|safe|Mi Fitness"
  "com.xiaomi.miui.phrase|safe|Phrase (оптимизатор)"
)

PIXEL=(
  "com.google.android.youtube|safe|YouTube"
  "com.google.android.apps.youtube.music|safe|YouTube Music"
  "com.google.android.gm|safe|Gmail"
  "com.google.android.apps.photos|safe|Photos"
  "com.google.android.apps.docs|safe|Drive"
  "com.google.android.apps.tachyon|safe|Duo"
  "com.google.android.apps.maps|safe|Maps"
  "com.google.android.apps.paidtasks|safe|Rewards"
  "com.android.chrome|safe|Chrome (если есть другой браузер)"
  "com.google.android.apps.turbo|safe|Device Health"
  "com.google.android.apps.wallpaper|safe|Wallpaper"
  "com.google.android.apps.nbu.files|safe|Files by Google"
  "com.google.android.apps.wellbeing|caution|Digital Wellbeing"
  "com.google.android.googlequicksearchbox|caution|Search/Assistant (виджет поиска)"
)

GENERIC=(
  "com.facebook.katana|safe|Facebook"
  "com.facebook.system|safe|Facebook system"
  "com.facebook.appmanager|safe|Facebook appmanager"
  "com.facebook.services|safe|Facebook services"
  "com.amazon.mShop.android|safe|Amazon"
  "com.netflix.mediaclient|safe|Netflix (если не используете)"
  "com.tmobile.pr.mytmobile|safe|My T-Mobile (carrier)"
  "com.google.android.gms|caution|Google Play Services — НЕ удалять без крайней нужды"
)

# ----------------------------------------------------------------------------
# Выбор и запуск
# ----------------------------------------------------------------------------
echo "Режим: $([ "$DRY_RUN" -eq 1 ] && echo 'DRY-RUN (ничего не меняется)' || echo 'APPLY')"
echo

if [ -z "$BRAND" ] || [ "$BRAND" = "all" ]; then
  process_brand "Samsung"        "${SAMSUNG[@]}"
  process_brand "Xiaomi/MIUI"    "${XIAOMI[@]}"
  process_brand "Google Pixel"   "${PIXEL[@]}"
  process_brand "Generic bloat"  "${GENERIC[@]}"
elif [ "$BRAND" = "samsung" ]; then
  process_brand "Samsung" "${SAMSUNG[@]}"
elif [ "$BRAND" = "xiaomi" ]; then
  process_brand "Xiaomi/MIUI" "${XIAOMI[@]}"
elif [ "$BRAND" = "pixel" ]; then
  process_brand "Google Pixel" "${PIXEL[@]}"
else
  echo "Неизвестный бренд: $BRAND (samsung|xiaomi|pixel|all)" >&2
  exit 1
fi

if [ "$DRY_RUN" -eq 1 ] && [ "$LIST_ONLY" -eq 0 ]; then
  echo "Это была симуляция. Для реального удаления добавьте --apply."
fi
