# Создание своего `.deb` для Sileo-lite

## Что поддерживается

Sileo-lite устанавливает **свои app-local пакеты**, а не произвольные jailbreak-твики. Обязателен `SileoLite/manifest.json`; поддерживаемые runtime:

| Runtime | Что делает |
|---|---|
| `javascript` | UTF-8 JS entry point под `SileoLite/`, исполняется через lara `JSTweakEngine` → SpringBoard RemoteCall |
| `resource` | файлы сохраняются внутри контейнера приложения |
| `configuration` | значения сохраняются как app-local конфигурация |

`native-library`, `springboard-extension` и `unknown` отклоняются: установщик не подменяет системные библиотеки, не запускает MobileSubstrate и не загружает SpringBoard extensions. `preinst`/`postinst`/`prerm`/`postrm` не выполняются. Все файлы пакета остаются в `Application Support/SileoLite/installed/<id>/contents`.

Поддерживаются `.deb` с plain, gzip и bzip2 `control.tar*`/`data.tar*`. XZ и zstd отклоняются. Платформа — `iphoneos-arm64` (также допустим `all`).

## Структура `.deb`

Пакет — обычный ar-контейнер:

```
debian-binary      # "2.0\n"
control.tar        # control (Package, Version, Architecture, ...)
data.tar           # SileoLite/manifest.json, JS и/или ресурсы
```

Для локального импорта метаданные зависимостей берутся из поля **`Depends` в `control`**. Зависимости из JSON-индекса репозитория для локального файла недоступны — индекса рядом нет. Поля `Conflicts`, `Provides`, `Replaces` также читаются из `control`.

## Быстрый способ: готовый сборщик

В репозитории есть [`Tools/build_sileolite_deb.py`](../Tools/build_sileolite_deb.py). Он требует только Python 3 и стандартную библиотеку.

Пример структуры проекта:

```
MyTweak/
└── SileoLite/
    ├── manifest.json
    ├── main.js
    └── Resources/
        └── accent.json
```

Сборка:

```sh
python3 Tools/build_sileolite_deb.py MyTweak/ MyTweak-1.0.0.deb \
  --section Tweaks \
  --depends "firmware (>= 27.0)"
```

Если твику нужна библиотека из репозитория:

```sh
python3 Tools/build_sileolite_deb.py MyTweak/ MyTweak-1.0.0.deb \
  --depends "firmware (>= 27.0), com.example.library (>= 1.0.0)"
```

Сборщик сам формирует `control` из манифеста (Package/Version/Name/Author/Description), пишет `SileoLite/manifest.json` и все файлы каталога в `data.tar`, проверяет наличие entry point и запрещает native runtime. Он создаёт plain-архивы; для gzip/bzip2 используйте свой упаковщик с той же структурой.

## `SileoLite/manifest.json`

Минимальный рабочий пример:

```json
{
  "schemaVersion": 1,
  "id": "com.hayaralv.mytweak",
  "name": "My Tweak",
  "version": "1.0.0",
  "author": "HayaraLV",
  "summary": "Example JavaScript tweak for Sileo-lite",
  "runtime": "javascript",
  "entryPoint": "SileoLite/main.js",
  "minIOS": "27.0",
  "architectures": ["iphoneos-arm64", "all"],
  "permissions": ["remote-call", "configuration"],
  "config": [
    {
      "key": "enabled",
      "title": "Enabled",
      "type": "toggle",
      "defaultValue": "true"
    },
    {
      "key": "label",
      "title": "Label",
      "type": "text",
      "defaultValue": "Aurora"
    }
  ]
}
```

- `schemaVersion` — `1`.
- `id` — нижний регистр, начинается с `a–z`, далее `a–z 0–9 + . -`, длина 2–128; `id` и `version` должны совпадать с `Package`/`Version` в `control` (сборщик выводит их из манифеста).
- `runtime` — `javascript`, `resource` или `configuration`.
- Для `javascript`: `entryPoint` — UTF-8 `.js` под `SileoLite/`, не больше 2 MiB. Скрипт должен быть валидным JavaScript.
- `architectures` — должен включать `iphoneos-arm64` или `all`.
- `permissions` — декларации для статического анализа и отчёта; это не выдача системных entitlements.
- `minIOS` — проверяется до установки и при старте.

### Поля config

`config` создаёт элементы в `Sileo-lite Options`:

| `type` | Допустимый `defaultValue` |
|---|---|
| `toggle` | `"true"` или `"false"` |
| `text` | строка до 1024 байт |
| `color` | `#RRGGBB` или `#RRGGBBAA` |
| `number`, `slider` | конечное число; учитываются `minimum`/`maximum` |
| `picker` | значение из непустого массива `options` |

`key` — JavaScript-совместимый идентификатор, не более 64 уникальных полей. `title` — до 80 символов. Сохранённые значения переживают обновление/замену версии и передаются в рантайм через `r_pref_bool`, `r_pref_str`, `r_pref_num`.

## JavaScript-твик

Доступные функции моста в `JSTweakEngine`:

- `log(message)` — журнал приложения;
- `r_pref_bool(key)`, `r_pref_str(key)`, `r_pref_num(key)` — значения из `config`;
- `r_class("ClassName")`, `r_sel("selector")`, `r_responds(object, selector)`, `r_nsstr("text")`;
- `r_msg2(target, selector, arg1, arg2, arg3, arg4)` и `r_msg2_main(...)` — вызов Objective-C сообщения через RemoteCall.

Пример:

```js
if (r_pref_bool("enabled")) {
  var boardClass = r_class("SpringBoard");
  var board = r_msg2(boardClass, "sharedInstance", "0x0", "0x0", "0x0", "0x0");
  log("Sileo-lite is managing " + r_pref_str("label") + " on " + board);
}
```

Этот код исполняется только после включения твика в Options **и** при живом подключении `Kernel R/W` + SpringBoard RemoteCall. Вызовы реально меняют состояние SpringBoard, поэтому ошибка в скрипте может привести к падению SpringBoard. Начинайте с простого чтения/логирования.

Статический анализатор блокирует, среди прочего, `eval`/динамический код, критический `dz_zero_system_file_page`, отклоняет native/Mach-O компоненты и помечает подозрительные динамические селекторы и высокорисковые шаблоны как Suspicious. Симуляция в песочнице использует mock-API и не имеет C-моста. Она полезна как предварительная оценка, но не гарантирует безопасность.

> **Проверено live:** создание `UIAlertController` из SpringBoard через текущий JS-мост оказывается нестабильным и может перезапустить SpringBoard. Не используйте этот путь для UI-демо. Встроенные примеры в `DemoTweaks/` используют SpringBoard `UIApplication.openURL:options:completionHandler:`; live-тест подтвердил запуск MobileSafari этим вызовом.

## Локальная установка

1. Соберите `.deb`.
2. Перенесите его в iPhone:
   - **Files → On My iPhone → Sileo-lite** (папка Documents приложения), затем откройте **Settings → Sileo-lite → Import Local .deb…** и выберите файл; либо
   - AirDrop / «Поделиться» → **Sileo-lite** — откроется экран проверки; либо
   - в приложении нажмите **Files…** в списке локальных пакетов.
3. Просмотрите SHA-256, манифест, security score, findings и результаты проверок.
4. Нажмите **Install** (или **Replace** для уже установленной версии) и подтвердите. Для Suspicious потребуется отдельное **Install Anyway**; Blocked установить нельзя.
5. Новый пакет по умолчанию выключен. Откройте **Options**, включите JS-рантайм и настройте параметры. Для этого нужен живой RemoteCall.

На нижней вкладке **Runtime** установленные JS-твики видны сразу после установки. Переключатель запускает JavaScriptCore → RemoteCall; если Kernel R/W или RemoteCall не подняты, приложение предложит поднять их с одним подтверждением и покажет прогресс.

Локальный файл всегда имеет trust **Unknown**: его SHA-256 вычисляется и фиксируется для транзакции, но независимого дайджеста издателя и подписи разработчика нет. Если в очереди уже есть действия, импорт блокируется до её завершения или очистки. Недостающие зависимости загружаются из настроенных репозиториев и проходят обычную политику доверия.

Если установка не удалась, откройте **Settings → Sileo-lite → Logs**; транзакция откатывается, установленная версия и её конфигурация сохраняются.

## Проверка перед установкой на телефон

В проекте есть генератор тестовых пакетов, 36 обычных unit-тестов и 2 opt-in live-теста:

```sh
python3 TestFixtures/make_fixtures.py
xcodebuild -project Sileo-lite.xcodeproj -scheme Sileo-lite \
  -destination 'platform=iOS,id=<DEVICE_UDID>' \
  -derivedDataPath /tmp/SileoLiteDeviceDerived -allowProvisioningUpdates test
```

`TestFixtures/repo` содержит реальные `.deb` и подписанный индекс; ключ генерируется заново при каждом запуске. Для локального импорта берите только Sileo-lite-совместимые `.deb`.
