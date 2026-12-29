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

Готовые исходники для изучения лежат в `DemoTweaks/Sources/OpenApp/SileoLite/`, `DemoTweaks/Sources/OpenSafari/SileoLite/` и `DemoTweaks/Sources/Gravity/SileoLite/`. Там же видны `manifest.json`, реальный `main.js` и поля конфигурации; собранные пакеты — в `DemoTweaks/Packages/`.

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
  "activation": "persistent",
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
- `activation` — `persistent` (по умолчанию) или `action`. `persistent` показывает switch и держит JSContext до выключения; `action` показывает кнопку **Run**, выполняет скрипт один раз и сразу уничтожает engine. Для `action` не нужен и не сохраняется `enabled`; `action` не восстанавливается после reconnect/background.
- Для `javascript`: `entryPoint` — UTF-8 `.js` под `SileoLite/`, не больше 2 MiB. Скрипт должен быть валидным JavaScript.
- `architectures` — должен включать `iphoneos-arm64` или `all`.
- `permissions` — декларации для статического анализа и отчёта; это не выдача системных entitlements.
- `minIOS` — проверяется до установки и при старте.

### Поля config

`config` создаёт элементы в `Sileo-lite Options`, а для установленного пакета с непустым `config` в карточке пакета появляется кнопка **Change**. Значение `color` открывается системным color well.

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
- `on_cleanup(function)` — зарегистрировать функцию восстановления. Она вызывается при выключении persistent-твика, перед background/terminate/respring teardown и перед уничтожением JSContext. Внутри cleanup bridge-вызовы ещё разрешены: можно вернуть цвета, снять behaviors, остановить анимации. Не храните там таймеры.
- `sileo_gravity_apply(options)`, `sileo_gravity_update(angle, magnitude)`, `sileo_gravity_explode(force)`, `sileo_gravity_stop()` — мост к проверенному upstream `CHGravityLite`, который применяет настоящие UIKit physics behaviors к иконкам SpringBoard. `options`: `includeDock`, `allowsRotation`, `magnitude`, `bounce`, `friction`, `resistance`, `angularResistance`, `explosionForce`. По умолчанию как в lara Gravity Lite: dock выключен, rotation включён, magnitude `1.0`, bounce `0.25`, friction `0.1`.

Пример:

```js
if (r_pref_bool("enabled")) {
  var boardClass = r_class("SpringBoard");
  var board = r_msg2(boardClass, "sharedInstance", "0x0", "0x0", "0x0", "0x0");
  log("Sileo-lite is managing " + r_pref_str("label") + " on " + board);
}
```

Этот код исполняется только после включения persistent-твика в Runtime/Options **и** при живом подключении `Kernel R/W` + SpringBoard RemoteCall. Вызовы реально меняют состояние SpringBoard, поэтому ошибка в скрипте может привести к падению SpringBoard. Начинайте с простого чтения/логирования.

### One-shot действие

One-shot твик — это обычный JavaScript, который должен завершиться сам. Оборачивайте его в IIFE: engine будет уничтожен сразу после выполнения, поэтому фоновые таймеры и постоянные observers не сохранятся.

```json
{
  "id": "com.example.openpage",
  "runtime": "javascript",
  "activation": "action",
  "entryPoint": "SileoLite/main.js",
  "config": [
    { "key": "url", "title": "URL to open", "type": "text", "defaultValue": "https://example.com" }
  ]
}
```

```js
(() => {
  var urlClass = r_class("NSURL");
  var applicationClass = r_class("UIApplication");
  var application = r_msg2_main(applicationClass, "sharedApplication", "0x0", "0x0", "0x0", "0x0");
  var string = r_nsstr(r_pref_str("url"));
  var url = r_msg2(urlClass, "URLWithString:", string, "0x0", "0x0", "0x0");
  var options = r_msg2(r_class("NSDictionary"), "dictionary", "0x0", "0x0", "0x0", "0x0");
  if (application !== "0x0" && url !== "0x0" && options !== "0x0") {
    r_msg2_main(application, "openURL:options:completionHandler:", url, options, "0x0", "0x0");
  }
})();
```

`action` не запускается автоматически при foreground/background reconnect. В Runtime на него можно нажать только явно кнопкой **Run** или строкой пакета.

### Persistent визуальный твик и cleanup

Gravity — пример правильной пары apply/cleanup. Тот же контракт используйте для любых цветов, blur, alpha, скрытия элементов и поведений SpringBoard:

```js
(() => {
  if (typeof sileo_gravity_apply !== "function") {
    log("gravity bridge is unavailable");
    return;
  }
  var applied = sileo_gravity_apply({
    includeDock: r_pref_bool("includeDock"),
    allowsRotation: r_pref_bool("allowsRotation"),
    magnitude: r_pref_num("magnitude") || 1.0,
    bounce: r_pref_num("bounce"),
    friction: r_pref_num("friction"),
    resistance: r_pref_num("resistance"),
    angularResistance: r_pref_num("angularResistance")
  });
  if (applied && typeof on_cleanup === "function") {
    on_cleanup(function() { sileo_gravity_stop(); });
  }
})();
```

Если `sileo_gravity_apply` не может найти SpringBoard icon lists/classes, bridge вернёт `false`, а не имитирует успех. Gravity проверен live на iPhone 14 Pro iOS 27.2.1: 9 иконок получили physics behaviors, затем `on_cleanup` вызвал `sileo_gravity_stop` и вернул их до teardown.

### Lifecycle

При уходе в background приложение сначала останавливает persistent-твики (с их `on_cleanup`), уничтожает RemoteCall и вызывает `ds_suspend_carrier()`. При foreground carrier восстанавливается через `ds_resume_carrier()`, `ds_run()` не повторяется, RemoteCall пересоздаётся только если он был подключён, после чего persistent-твики запускаются заново. Перед respring/terminate выполняется полный `ds_fini()`. Поэтому cleanup должен быть идемпотентным: он может выполниться и при обычном выключении, и при background.

Статический анализатор блокирует, среди прочего, `eval`/динамический код, критический `dz_zero_system_file_page`, отклоняет native/Mach-O компоненты и помечает подозрительные динамические селекторы и высокорисковые шаблоны как Suspicious. Симуляция в песочнице использует mock-API и не имеет C-моста. Она полезна как предварительная оценка, но не гарантирует безопасность.

> **Проверено live:** создание `UIAlertController` из SpringBoard через текущий JS-мост оказывается нестабильным и может перезапустить SpringBoard. Не используйте этот путь для UI-демо. Встроенные one-shot примеры в `DemoTweaks/` используют SpringBoard `UIApplication.openURL:options:completionHandler:`; live-тест подтвердил запуск MobileSafari этим вызовом. Gravity live-тест подтвердил реальные physics behaviors и последующее восстановление иконок.

## Локальная установка

1. Соберите `.deb`.
2. Перенесите его в iPhone:
   - **Files → On My iPhone → Sileo-lite** (папка Documents приложения), затем откройте **Settings → Sileo-lite → Import Local .deb…** и выберите файл; либо
   - AirDrop / «Поделиться» → **Sileo-lite** — откроется экран проверки; либо
   - в приложении нажмите **Files…** в списке локальных пакетов.
3. Просмотрите SHA-256, манифест, security score, findings и результаты проверок.
4. Нажмите **Install** (или **Replace** для уже установленной версии) и подтвердите. Для Suspicious потребуется отдельное **Install Anyway**; Blocked установить нельзя.
5. Новый persistent-пакет по умолчанию выключен; one-shot пакету флаг `enabled` не нужен. Откройте **Runtime** и нажмите switch (persistent) или **Run** (action). Параметры меняются через **Change** в карточке пакета или **Sileo-lite Options**. Для исполнения нужен живой Kernel R/W + RemoteCall.

На нижней вкладке **Runtime** установленные JS-твики видны сразу после установки. Persistent-твик показывает switch, one-shot — кнопку **Run**; если Kernel R/W или RemoteCall не подняты, приложение предложит поднять их с одним подтверждением и покажет live-прогресс. Цветные поля открываются системным color well, sliders — в экране параметров. Gravity после включения реально двигает иконки SpringBoard, а при выключении/background/respring возвращает их.

Локальный файл всегда имеет trust **Unknown**: его SHA-256 вычисляется и фиксируется для транзакции, но независимого дайджеста издателя и подписи разработчика нет. Если в очереди уже есть действия, импорт блокируется до её завершения или очистки. Недостающие зависимости загружаются из настроенных репозиториев и проходят обычную политику доверия.

Если установка не удалась, откройте **Settings → Sileo-lite → Logs**; транзакция откатывается, установленная версия и её конфигурация сохраняются.

## Проверка перед установкой на телефон

В проекте есть генератор тестовых пакетов, 39 обычных unit-тестов и 5 opt-in live-тестов:

```sh
python3 TestFixtures/make_fixtures.py
xcodebuild -project Sileo-lite.xcodeproj -scheme Sileo-lite \
  -destination 'platform=iOS,id=<DEVICE_UDID>' \
  -derivedDataPath /tmp/SileoLiteDeviceDerived -allowProvisioningUpdates test
```

`TestFixtures/repo` содержит реальные `.deb` и подписанный индекс; ключ генерируется заново при каждом запуске. Для локального импорта берите только Sileo-lite-совместимые `.deb`.

## Публикация в библиотеку

Публичный сайт: [hayaralv.github.io/Sileo-lite/](https://hayaralv.github.io/Sileo-lite/). Его исходники лежат в `site/`, а `library.json`, `welcome.json` и Debian-репозиторий `repo/Packages` обслуживаются GitHub Pages.

1. Соберите `.deb` описанным выше способом.
2. Добавьте строку `(путь, категория, [features], isTestFixture)` в `PACKAGES` в [`Tools/build_library_site.py`](../Tools/build_library_site.py). Например: `("MyTweak-1.0.0.deb", "Visual", ["colors", "springboard"], False)`.
3. Запустите:

```sh
python3 Tools/build_library_site.py
```

Скрипт проверит `Package`/`Version` в `control` против `SileoLite/manifest.json`, посчитает SHA-256, скопирует `.deb` в `site/library/` и `site/repo/debs/`, обновит `library.json`, `repo/Packages` и выведет список. Он намеренно публикует только явно перечисленные безопасные пакеты: `TestFixtures` с `danger`/`corrupt`/native никогда не попадают в библиотеку.

4. Опубликуйте каталог `site/` в ветку `gh-pages` (Pages для проекта уже настроен на неё) или используйте свой Pages-workflow:

```sh
stage=$(mktemp -d)
cp -R site/. "$stage"/
cd "$stage"
git init --object-format=sha256 -b gh-pages
git add -A && git commit -m "Publish Sileo-lite Library"
git push --force https://github.com/HayaraLV/Sileo-lite.git gh-pages
```

5. Проверьте `welcome.json`, `library.json`, `repo/Packages` и один `.deb` по HTTPS. Приложение при следующем холодном запуске само подтянет новый заголовок и список пакетов; обновлять его для этого не нужно.

Сайт также является источником Sileo-lite: `https://hayaralv.github.io/Sileo-lite/repo/`. Это неподписанный Debian-индекс, поэтому пакеты будут иметь trust Unknown и потребуют подтверждения — как и local import. Для подписанного JSON-индекса нужен отдельный Ed25519 public key и `.sig`, генератор сайта его пока не создаёт.
