# Деблоат старого Android-телефона (без root)

Убираем рекламу, трекеры и дублирующие системные приложения производителя
(Samsung/Xiaomi/Google), не прошивая телефон и без root. Всё делается через
**ADB** из «Меню разработчика» — ровно как сейчас чистят старые телевизоры.

При удалении через `pm uninstall --user 0` приложение исчезает **только для
текущего пользователя** и не трогает системный раздел. Откат — сброс до
заводских настроек (или `adb shell pm install-existing <pkg>`).

## 1. Включить отладку

1. Настройки → «О телефоне» → 7 раз тапните «Номер сборки» → появится
   «Параметры разработчика».
2. Параметры разработчика → включите **«Отладка по USB»**.
3. (Android 11+) можно вместо кабеля использовать **«Беспроводная отладка»**
   и подключиться по IP: `adb connect IP:порт` (порт показывается в меню).

## 2. Установить ADB на компьютер

- Windows/Mac/Linux: [Android Platform Tools](https://developer.android.com/tools/releases/platform-tools)
- Linux: `sudo apt install android-tools-adb`
- Проверка: `adb devices` — должен показать ваш телефон со статусом `device`
  (и запросить разрешение на экране телефона).

## 3. Запустить деблоат

```bash
# симуляция: покажет, что будет удалено, ничего не меняет
bash adb/debloat.sh

# реально удалить для авто-определённого бренда
bash adb/debloat.sh --apply

# только конкретный бренд + «опасные» пакеты
bash adb/debloat.sh --brand xiaomi --aggressive --apply

# ПОЛНАЯ ОЧИСТКА: весь мусор со всех списков, включая caution
bash adb/debloat.sh --all --apply

# просто список пакетов без устройства
bash adb/debloat.sh --list
```

> **Полная очистка (`--all --apply`)** удаляет и пакеты с меткой `caution`
> (Mi Cloud/Account, Security Center, Samsung Pass, Digital Wellbeing и т.п.).
> Для выделенного хаба это нормально, но перед запуском убедитесь, что не
> нужны соответствующие функции (например, вход по Mi-аккаунту). Всё
> обратимо сбросом до заводских настроек.

Скрипт сам проверяет наличие `adb` и подключённого устройства, пропускает
отсутствующие пакеты и по умолчанию **не трогает** пакеты с меткой `caution`
(их надо включать флагом `--aggressive`). Если `uninstall` не проходит —
пакет автоматически **отключается** (`disable-user`).

## 4. Что удаляется (по умолчанию — только safe)

| Бренд      | Примеры safe-мусора                                              |
|------------|------------------------------------------------------------------|
| Samsung    | Bixby, AR Zone, Game Home/Hub, Tips, Edge panels, Samsung Internet |
| Xiaomi     | MIUI Analytics, Cleaner, Mi Browser, GetApps, Game Center, mSa    |
| Pixel      | YouTube, Music, Gmail, Photos, Drive, Chrome (опц.), Files       |
| Любой      | Facebook (stub), Amazon, Netflix, carrier-приложения              |

**caution** (нужен `--aggressive`): Samsung Pass, Find My Mobile, Weather
daemon; Xiaomi Security Center, Mi Cloud, Account; Pixel Digital Wellbeing,
Search/Assistant; Google Play Services (лучше не трогать вообще).

### Xiaomi 13T Pro / HyperOS (важно)

- **Прошить Linux вместо Android нельзя**: bootloader на 13T Pro заблокирован,
  Xiaomi с 2024 г. фактически не выдаёт разрешение на разблокировку для этой
  серии, а порта под Dimensity 9200+ в postmarketOS/UBports и нет.
- **Деблоат через ADB — лучший вариант**: запускайте
  `bash adb/debloat.sh --brand xiaomi --apply`. Особенно рекомендуется убрать
  `com.miui.systemAdSolution` (mSa) — это выключает системную рекламу в
  приложениях Xiaomi/Google, и `com.xiaomi.joyose` (агрессивный трекер
  производительности/рекламы).
- Для 24/7-хаба включите в HyperOS «Защиту аккумулятора» (ограничение заряда
  ~80%), чтобы не деградировала батарея при постоянном питании.

## 5. Как вернуть, если что-то сломалось

```bash
# вернуть один пакет
adb shell pm install-existing com.samsung.android.fmm

# или полный сброс
adb shell recovery --wipe_data && adb reboot recovery
```

## 6. Почему это полезно для old-phone-hub

После деблоата меньше фоновых процессов → телефон меньше греется и жрёт
батарею в режиме 24/7, когда он работает хабом (см. `README.md`).
