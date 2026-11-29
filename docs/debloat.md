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

Скачайте **SDK Platform Tools** с официального источника:
https://developer.android.com/tools/releases/platform-tools (кнопка
«Download for Windows / Mac»).

### Windows (подробно)

**Шаг 1 — скачать Platform Tools**
- Откройте https://developer.android.com/tools/releases/platform-tools
- В блоке «Downloads» нажмите **platform-tools-latest-windows.zip**.
- Распакуйте в `C:\platform-tools` (чтобы получилось `C:\platform-tools\adb.exe`).

**Шаг 2 — драйвер USB (иначе телефон не увидится)**
- Вариант А (Xiaomi): скачайте «Xiaomi USB Driver» или установите Mi PC Suite
  (https://pcsuite.mi.com/).
- Вариант Б (универсальный): «Google USB Driver» с той же страницы
  (https://developer.android.com/tools/releases/usb-driver) — распакуйте,
  например, в `C:\usb_driver`.
- Установка через Диспетчер устройств, если телефон виден с жёлтым «!»:
  1. Правой кнопкой по «Пуск» → **Диспетчер устройств**.
  2. Найдите телефон в «Другие устройства» (название вроде «Android»/«Xiaomi»).
  3. Правой кнопкой → **Обновить драйвер** → «Найти на этом компьютере» →
     укажите папку `C:\usb_driver` (или папку драйвера Xiaomi) → «Установить».

**Шаг 3 — включить отладку на телефоне**
- Настройки → «О телефоне» → 7 раз тапните «Версия MIUI/HyperOS» (или
  «Номер сборки»), пока не появится «Вы — разработчик».
- Настройки → «Расширенные настройки» → **Параметры разработчика** →
  включите **«Отладка по USB»**.

**Шаг 4 — подключить и разрешить**
- Вставьте кабель. В уведомлении на телефоне выберите **«Передача файлов (MTP)»**.
- Появится диалог «Разрешить отладку по USB?» → нажмите **ОК** (поставьте
  галочку «всегда для этого компьютера»).

**Шаг 5 — проверить adb**
- Откройте PowerShell, перейдите в папку и проверьте:
  ```powershell
  cd C:\platform-tools
  .\adb devices
  ```
  Должно появиться что-то вроде `abcdef1234567890  device`. Если `unauthorized`
  — посмотрите на телефон и подтвердите. Если пусто — проблема с драйвером
  (вернитесь к шагу 2).

**Шаг 6 — запустить деблоат**
- Скрипт `debloat.sh` — bash-скрипт, поэтому на Windows используйте **Git Bash**
  (ставится вместе с Git for Windows, https://git-scm.com). Кликните правой
  кнопкой по папке `old-phone` → **Git Bash Here**.
  ```bash
  ADB=/c/platform-tools/adb bash adb/debloat.sh --all --apply
  ```
- Удобнее один раз добавить `C:\platform-tools` в **PATH** (Система →
  Переменные среды → PATH → Изменить → Добавить), перезапустить терминал —
  тогда достаточно:
  ```bash
  bash adb/debloat.sh --all --apply
  ```
- Перед `--apply` можно прогнать `bash adb/debloat.sh --all` — просто покажет,
  что удалится, без изменений.

### macOS

1. Распакуйте zip, например, в `~/platform-tools`.
2. В Terminal:
   ```bash
   chmod +x ~/platform-tools/adb
   xattr -d com.apple.quarantine ~/platform-tools/adb   # если macOS блокирует запуск
   echo 'export PATH=$PATH:~/platform-tools' >> ~/.zshrc  # добавить в PATH (zsh)
   ```
   (для bash вместо `~/.zshrc` используйте `~/.bash_profile`), затем перезапустите
   терминал.
3. Подключите телефон, разрешите отладку, проверьте `adb devices`.
4. Из папки репозитория:
   ```bash
   bash adb/debloat.sh --all --apply
   ```
   Если `adb` не в PATH, укажите путь: `ADB=~/platform-tools/adb bash adb/debloat.sh --all --apply`.

### Linux

```bash
sudo apt install android-tools-adb
adb devices   # статус должен стать 'device'
```

> Драйверы для Mac обычно не нужны. На всех ОС, если `adb devices` показывает
> `unauthorized` — разблокируйте телефон и нажмите «Разрешить» в диалоге
> отладки (поставьте галочку «всегда»).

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
