# Sileo-lite: руководство разработчика твиков

Это основная справка по созданию, сборке, установке и публикации твиков Sileo-lite. Если нужен готовый визуальный эффект — используйте native visual bridge. Если нужна своя логика — JavaScript + RemoteCall.

**Поддержка:** все устройства на **iOS 27.0–27.2.1**. Исторически протестировано на **iPhone 16 Pro и iPhone 14 Pro**; build 59 проверен на **iPhone 14 Pro** (SE 2 и iPhone Air — устройства тестера, в этом прогоне недоступны). iPhone 16 Pro не тестировался: developer disk image сначала не монтировался, затем устройство было заблокировано.

> **Начните здесь (v2.0.0):** новый реальный системный слой и примеры для Control Center, Dynamic Island, SpringBoard, Lock Screen, Status Bar, Dock, App Switcher, UIKit и Core Animation — в [`SYSTEM_UI_API.md`](SYSTEM_UI_API.md). Все новые имена аддитивны; старые твики и `sileo_*` не меняются.

## 1. Способы и возможности

| Способ | Что умеет | Как включается |
|---|---|---|
| `persistent` JavaScript | Постоянный твик: switch, параметры, `on_cleanup`. Может вызывать RemoteCall и native visual bridges | Switch в карточке пакета (Packages) |
| `action` JavaScript | Однократное действие: кнопка **Run**, после выполнения engine уничтожается | Кнопка **Run** в карточке пакета (Packages) |
| Native visual bridge внутри JS | Реальные эффекты SpringBoard: Gravity, снег, формы иконок (включая custom PNG-маску), плавающая иконка Sileo, lock-screen AniTime, формат часов статус-бара, цвета статус-бара, Dynamic Island Glow, размер Dock/сетки и скрытие подписей, экспериментальный iPad-style Floating Dock, окна приложений MilkyWay, Liquid Glass / Solarium (глобальные CFPreferences через SpringBoard), полный Cylinder 2.0.0 с Lua 5.5.1 | `sileo_gravity_*`, `sileo_snow_*`, `sileo_icon_shapes_*`, `sileo_icon_orbit_*`, `sileo_anitime_*`, `sileo_status_clock_*`, `sileo_statusbar_colors_*`, `sileo_island_glow_*`, `sileo_sb_layout_*`, `sileo_floating_dock_*`, `sileo_milkyway_*`, `sileo_cylinder_*`, `sileo_solarium_*` |
| `resource` | Файлы внутри контейнера приложения | Ставятся локально, в системные процессы не попадают |
| `configuration` | App-local значения | То же |
| `native-library` | **Экспериментально:** один сторонний `.dylib` выполняется внутри процесса Sileo-lite через native plugin ABI 1. Нужен manifest schema 2, `type: native_plugin`; без SPTM, без инъекции в SpringBoard | Switch в карточке пакета; после установки/обновления выключен |
| `springboard-extension` | **Не поддерживается**: для загрузки в SpringBoard нужен будущий внедрённый загрузчик | Отклоняется на проверке |

**Главное правило для визуалов:** эффект должен быть создан в SpringBoard, а не в окне Sileo-lite. Если твику нужно, чтобы его было видно на Home Screen после ухода из приложения, укажите `"background": "persist"` и зарегистрируйте `on_cleanup` для выключения. Если JS-оверлей должен ещё и **двигаться/реагировать на тапы в фоне**, нужен отдельный режим `"background": "hold"` и `backgroundHold(false)` при закрытии — см. [`TWEAK_AUTHORING.md`](TWEAK_AUTHORING.md).

Сторонние `.dylib`: контракт, manifest, C ABI, code signing, ограничения и задел под будущий SpringBoard/SPTM-загрузчик — в [`NATIVE_PLUGINS.md`](NATIVE_PLUGINS.md). Готовый C-пример — в [`Examples/NativePlugin`](../Examples/NativePlugin/README.md).

JS→`.deb` builder работает в **Developer Studio** (вкладка Develop или Settings → Sileo-lite): проект с manifest/main.js и вложенными папками собирается в настоящий `.deb`, сохраняется в Documents на iPhone, устанавливается в Packages и показывает нижнее уведомление. Сборка проверяет manifest и синтаксис JS, включает все файлы/пустые папки и спрашивает отображаемое имя твика. Командная сборка из этого руководства остаётся доступной.

## 2. Быстрый старт

Структура пакета:

```
MyTweak/
└── SileoLite/
    ├── manifest.json
    ├── main.js
    └── Resources/
        └── anything.json
```

Пример установки и запуска:

1. Соберите `.deb` (раздел 6).
2. Установите его из встроенного источника **Sileo-lite Library** или через **Import Local .deb** (кнопка есть и в **Packages**, и в **Settings → Sileo-lite**).
3. Откройте меню по аватару на Featured → **Runtime** → **Verify / Start Runtime**, подтвердите запуск. Секция Runtime в меню профиля больше не содержит список твиков.
4. Откройте установленный твик во вкладке **Packages** и включите switch в карточке пакета; one-shot запускается кнопкой **Run** там же.
5. Параметры меняйте кнопкой **Change** в карточке пакета.

Исходники 13 визуалов библиотеки в текущей ветке — `DemoTweaks/Sources/<Name>/SileoLite/`. Публичный `gh-pages` (59 пакетов) содержит эти 13 визуалов, 45 портов и Cask 3; Liquid Glass (Solarium) требует build `>=67`, Cask 3 — `>=66`, Cylinder 2.0.0 — `>=49`, SpringBoard Layout, Floating Dock, MilkyWay и все порты — `>=45`. Собранные `.deb` не хранятся в проекте как встроенные ресурсы; генератор сайта кладёт их только в публикуемый репозиторий.

```sh
# Gravity 2.0.1
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/Gravity \
  build/package-output/DemoGravity-2.0.1.deb --depends "firmware (>= 27.0)"

# Snow
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/Snow \
  build/package-output/DemoSnow-1.0.0.deb --depends "firmware (>= 27.0)"
```

Сборщик требует только Python 3 и стандартную библиотеку. Он формирует `control`, `SileoLite/manifest.json` и plain ar/tar; xz/zstd и maintainer scripts не используются.

## 3. `SileoLite/manifest.json`

```json
{
  "schemaVersion": 1,
  "id": "com.example.myvisual",
  "name": "My Visual",
  "version": "1.0.0",
  "author": "Developer",
  "summary": "Short description shown in packages and the library.",
  "runtime": "javascript",
  "activation": "persistent",
  "background": "persist",
  "entryPoint": "SileoLite/main.js",
  "minIOS": "27.0",
  "architectures": ["iphoneos-arm64", "all"],
  "permissions": ["remote-call", "configuration"],
  "config": [
    { "key": "amount", "title": "Amount", "type": "slider", "defaultValue": "1.0", "minimum": 0, "maximum": 3, "step": 0.05 },
    { "key": "enabled", "title": "Enabled", "type": "toggle", "defaultValue": "true" }
  ]
}
```

| Поле | Значение |
|---|---|
| `schemaVersion` | `1` |
| `id` | нижний регистр, `a-z0-9+.-`, 2–128 символов; совпадает с `Package` в `control` |
| `version` | Debian-версия; совпадает с `Version` |
| `runtime` | `javascript`, `resource` или `configuration` |
| `activation` | `persistent` (по умолчанию) или `action` |
| `background` | `restore` (по умолчанию), `persist` или `hold` |
| `entryPoint` | UTF-8 JS под `SileoLite/`, до 2 MiB (для JS-пакетов обязателен) |
| `minIOS` | проверяется до установки |
| `architectures` | должен включать `iphoneos-arm64` или `all` |
| `permissions` | декларации для отчёта и анализа; не entitlements |
| `supportedBuilds` | необязательный массив условий по CFBundleVersion Sileo-lite: `">=45"`, `"<48"`, `">45"`, `"<=48"`, `"=47"`, точное `"47"` или несколько условий через запятую; пустой список не ограничивает сборку |
| `config` | до 64 уникальных полей, см. ниже |

`supportedBuilds` (или snake-case `supported_builds`) — гейт версии Sileo-lite для твиков. Записи массива объединяются по **OR**, а условия внутри одной записи — по **AND**:

- `">=45"` — build 45, 46, 47, 48 и выше;
- `"<48"`, `"<=48"`, `">45"`, `"=47"`, `"47"` — точное или сравнительное условие;
- `">=45,<48"` — диапазон 45–47;
- `[">=45,<46", ">=47"]` — build 45 или 47 и выше;
- `"*"` — любая сборка.

Числа сравниваются как номера сборок, поэтому `>=46` принимает 47 и 48. Для 2.0.0 RRC библиотека использует `">=45"` вместо жёсткого перечисления. `PackageVerifier` блокирует установку на несовместимой сборке (`build` check), а `TweakRuntimeManager.start`/`runOnce` повторно проверяют build при запуске. Пустой/отсутствующий список сохраняет поведение старых пакетов. Ultimate-лицензия с capability `build-override` получает warning-override этого гейта (см. [`ULTIMATE_ACCESS.md`](ULTIMATE_ACCESS.md)); остальные проверки пакета не отключаются.

### `activation`

- `persistent` — карточка пакета в Packages показывает switch. JSContext остаётся жив, пока твик включён; настройки перезапускают его. `on_cleanup` выполняется при выключении и teardown.
- `action` — карточка пакета показывает **Run**. Скрипт выполняется один раз, engine сразу освобождается, `enabled` не сохраняется и действие не воспроизводится после reconnect/background. Используйте IIFE и синхронные вызовы.

### `background`

- `restore` — при уходе в фон выполняется остановка: `on_cleanup`, RemoteCall destroy, carrier suspend. Эффект исчезает.
- `persist` — JS-engine и native-эффект остаются; RemoteCall и kernel carrier всё равно безопасно отключаются. При foreground RemoteCall/re-carrier восстанавливаются, а engine не перезапускается. Нужен для визуалов, которые должны быть видны на Home Screen.
- `hold` — для **интерактивного JS-оверлея**: приложение и RemoteCall остаются живы в фоне, беззвучный audio hold удерживает JS-таймеры и polling; native-эффект тоже остаётся. Закрывая оверлей, вызовите `backgroundHold(false)`. Это дороже по батарее и не является SpringBoard-инъекцией; полный контракт, диагностика и live-проверка — в [`TWEAK_AUTHORING.md`](TWEAK_AUTHORING.md).

> `background: persist` сохраняет native-эффект в SpringBoard. Если приложение убить из app switcher, эффект может остаться до respring. Это ожидаемо для визуалов; для Gravity в режиме `shake` второй shake возвращает иконки.

> `background: hold` удерживает процесс Sileo-lite. Без `backgroundHold(false)` или выключения пакета приложение останется в фоне с активным RemoteCall. Перед публикацией проверьте закрытие оверлея, выключение пакета и отсутствие новых panic; это не замена отсутствующим Jinsb-методам и SpringBoard-хукам.

### `config`

`config` создаёт параметры в **Sileo-lite Options** и кнопку **Change** в карточке любого установленного пакета.

| `type` | Значение по умолчанию | JS |
|---|---|---|
| `toggle` | `"true"` / `"false"` | `r_pref_bool(key)` |
| `text` | строка до 1024 байт | `r_pref_str(key)` |
| `color` | `#RRGGBB` или `#RRGGBBAA` | `r_pref_str(key)`; UI — системный color well |
| `number`, `slider` | конечное число; `minimum`/`maximum`/`step` | `r_pref_num(key)` |
| `integer` | целое число; `minimum`/`maximum`; дробный default отклоняется | `r_pref_num(key)` / `pref(key)` → number; UI — числовая клавиатура |
| `picker` | значение из `options` | `r_pref_str(key)` |
| `image` | пусто или `images/<name>.png` | `r_pref_str(key)`; UI — нажатие на строку открывает PNG-пикер, файл нормализуется в 512×512 |

`image` добавлен в v1.0.0. Пользователь нажимает на строку поля и выбирает PNG в Files; приложение проверяет сигнатуру PNG, уменьшает изображение и вписывает его с сохранением пропорций в прозрачный квадрат 512×512 в `Application Support/SileoLite/images/`, а в config сохраняет относительный путь. Поле `defaultValue` может быть пустым. Если значение уже задано, нажатие на строку открывает меню замены PNG или сброса на встроенный вариант. Это позволяет твику получить собственное изображение без изменения app bundle; отображаемый размер должен задаваться собственным `slider`-параметром твика, а не пикселями файла. Для `Icon Shapes` в режиме `custom` альфа-канал PNG используется как маска: прозрачный фон обязателен.

`integer` предназначен для счётчиков (число иконок Dock, столбцы, строки, паузы в целых единицах). Значение `5.33`, `6.78`, `5.0` или `dock` не проходит проверку manifest/конфигурации: `PackageVerifier.configFieldValid` требует каноническую запись `Int`, а `PackageManager.setConfiguration` возвращает ошибку вместо молчаливой замены на default. UI использует `.numbersAndPunctuation`, но окончательная проверка остаётся на стороне хранилища. Для дробных величин по-прежнему используйте `number`/`slider`.

Цвета, intensities, sizes и т.п. должны быть обычными `config`-полями, а не захардкоженными значениями. `Change` работает для всех будущих твиков одинаково.

### Cyanide-совместимые `.deb` и JS-твики

Sileo-lite принимает `.deb` с `SileoLite/manifest.json` и обычные `.deb` без него. Формат остаётся `.deb`; переход на ~~`.ldeb`~~ отменён в [`ROADMAP.md`](ROADMAP.md).

**Обычный `.deb`:**

- `control` должен содержать `Package` и `Version`; `Name`, `Author`, `Description` берутся из `control`, если есть.
- Если `SileoLite/manifest.json` отсутствует, runtime выводится из payload: первый UTF-8 `.js`-файл до 2 MiB считается JavaScript-твиком, иначе пакет устанавливается как app-local resources.
- `SileoLite/manifest.json` (если присутствует) по-прежнему имеет приоритет и проверяется строго.
- Локальный импорт через **Import Local .deb** поддерживает и manifest-пакеты, и обычные `.deb`.

**Cyanide JSON-источник** (URL заканчивается на `.json`):

```json
{
  "repoName": "Example Repo",
  "author": "Developer",
  "tweaks": [
    {
      "id": "com.example.myjs",
      "name": "My JS Tweak",
      "description": "Direct JavaScript tweak",
      "version": "1.0.0",
      "scriptURL": "https://example.com/tweaks/myjs.js"
    }
  ]
}
```

- Обязательные поля tweak: `id`, `name`, HTTPS `scriptURL`; `version` по умолчанию `0.0.0`, `author` наследуется от репозитория.
- Ограничения как в Cyanide: JSON до 512 KiB, до 256 tweak-записей на источник, `.js` до 512 KiB. Некорректные записи пропускаются.
- `scriptURL` скачивается, проверяется SHA-256 (если указан) и упаковывается в настоящий `.deb` с `SileoLite/manifest.json` и `SileoLite/main.js` до verifier/install. Установленный артефакт — только `.deb`; прямой JS в хранилище не попадает.
- `@param`-комментарии в JS разбираются в поля конфигурации:

```js
// @param: switch | enabled | Enabled | true
// @param: text | label | Label | Hello
// @param: color | tint | Tint | #FFAA00
// @param: slider | amount | Amount | 2 | 0-5
// @param: number | count | Count | 3
```

Формат строки: `@param: <switch|text|color|slider|number|integer> | <jsVariable> | <Label> | <default> [| <min>-<max>]`. Значения компилируются в `var <jsVariable> = ...;` перед скриптом. `integer` принимает только целый default; диапазон задаётся целыми `min`/`max`. Поскольку это эвристика по комментариям, а не manifest-схема, такие поля **явно помечаются WARNING** в экране **Configure** (и в отчёте проверки). Перед изменением параметров просмотрите скрипт. До 64 полей, невалидные имена/дубли игнорируются.

**JSON с встроенным скриптом (`packages[].script` + `prefs[]`)** (inline-script источник):

```json
{
  "name": "Example Community Source",
  "packages": [
    {
      "id": "com.example.inline",
      "name": "Inline Tweak",
      "version": "1.0.0",
      "author": "Developer",
      "description": "Inline JavaScript with declarative prefs",
      "script": "const on = pref('enabled') ?? false; log(on);",
      "prefs": [
        { "kind": "switch", "key": "enabled", "title": "Enabled", "default": 1 },
        { "kind": "slider", "key": "size", "title": "Size", "default": 100, "min": 70, "max": 130, "step": 5 }
      ]
    }
  ]
}
```

- `script` хранится прямо в JSON и упаковывается в `.deb` (до 2 MiB) перед проверкой; он проходит тот же `SecurityAnalyzer` и mock-sandbox.
- `prefs[]` преобразуется в поля **Configure**: поддерживаются `switch`, `slider`, `number`, `integer`, `text`, `color`, `choice`/`picker`; `note`/`label`/`header`/`section` пропускаются. `min`, `max`, `step`, `default`, `options` учитываются; для `integer` дробный default отбрасывается. Такие поля тоже явно помечаются **WARNING** (метаданные из JSON, а не из `SileoLite/manifest.json`).
- В скрипте доступна функция `pref(key)`: она возвращает значение с типом поля (`switch` → boolean, `slider`/`number` → number, `integer` → целое number, `text`/`color`/`picker` → string). В рантайме и sandbox значение `integer` округляется до целого, но UI/хранилище должны отклонять дробный ввод заранее. Поддерживаются современные `??` и `?.` (анализатор нормализует их для встроенного Esprima 4, не изменяя исполняемый скрипт).

**Jinsb-источники.** Можно указать URL на `repo.json`/`stable.json`, на корень сайта (тогда Sileo-lite сама пробует `repo.json` и `stable.json`) или на JSON с `packages[]`. Поддерживаются:

- `packages[].script` + `prefs[]` (inline, до 2 MiB скрипта);
- `packages[].file`, указывающий на per-package JSON с `script`/`prefs` (до 2 MiB); SHA-256 JSON из индекса проверяется до упаковки;
- `tweaks[]` с `scriptURL` (до 512 KiB) — скрипт скачивается и упаковывается в `.deb`;
- готовые `.deb` по `file`/`filename` в JSON-индексе.

Во всех случаях Sileo-lite создаёт/проверяет `.deb` с control и manifest и устанавливает только его; JSON остаётся входным форматом источника. `always()` реализован как удалённый `method_setImplementation` с константным IMP (`YES/NO`) и восстанавливает оригинал через `turn(false)` и при остановке движка. `filter` и полноценный перехват вызова в `hook` по-прежнему не реализованы; `hook` остаётся polling-адаптером. Скрипты, которым нужно настоящее перехватывание, могут работать частично — это отмечается в проверке и требует отдельного теста перед публикацией.

## 4. JavaScript-рантайм

Скрипт исполняется в настоящем JavaScriptCore (`JSTweakEngine`), bridge-функции вызывают SpringBoard через RemoteCall. Доступны:

- `log(...values)` — в Sileo-lite Logs.
- `r_pref_bool`, `r_pref_str`, `r_pref_num` — значения `config`; в inline-скриптах также `pref(key)` с типом из `prefs[]`.
- `r_class("ClassName")`, `r_sel("selector")`, `r_responds(object, selector)`, `r_nsstr("text")`.
- `r_msg2(target, selector, a1, a2, a3, a4)` и `r_msg2_main(...)` — Objective-C сообщения через RemoteCall.
- `cls("ClassName")` — объект-прокси класса; `obj.sel(...)` / `obj['sel'](...)` / `obj.call('sel', ...)` вызывают Objective-C селектор через RemoteCall, а `obj` можно сравнивать и приводить к строке.
- `views("ClassName")` — массив видимых экземпляров класса в окнах SpringBoard.
- `hook("ClassName", "selector", function(self, ...args) { ... })` — совместимая обёртка; в Sileo-lite изменения применяются через polling/наблюдение. `always("ClassName", "selector", 0|1)` — настоящий удалённый class_replaceMethod override с восстановлением IMP.
- `onPrefs(function)` — применяется к уже запущенному движку без перезапуска (см. живое обновление параметров ниже), `onSwitch(function(enabled))` — реакция на включение/выключение, `whenGone(object, selector, arg)` — отложенное действие после исчезновения объекта.

- `after(seconds, fn)`, `every(seconds, fn)` — таймеры в секундах (не native-эффекты SpringBoard); `every` возвращает функцию остановки.
- `device` — объект с моделью/версией iOS для условий в скрипте.
- `setTimeout`, `clearTimeout`, `setInterval`, `clearInterval` — таймеры приложения.
- `on_cleanup(function)` — функция восстановления.
- `backgroundHold(on)` — только для manifest с `"background": "hold"`: снять или вернуть удержание Runtime/аудиосессии для интерактивного оверлея. Закрывая окно, вызовите `backgroundHold(false)`; при работе в фоне это сначала безопасно отсоединит RemoteCall/carrier. Возвращает `true/false` и пишет причину в Logs. Подробности — [`TWEAK_AUTHORING.md`](TWEAK_AUTHORING.md).
- Native visual bridge — см. раздел 5.

### Живое обновление параметров (v1.1.0)

Слайдер в **Configure** применяет изменения, пока пользователь ведёт ползунок: значение сохраняется с коротким debounce (180 мс), а запущенный движок получает новую конфигурацию через `onPrefs` без остановки/перезапуска. Для этого:

- `r_pref_str`, `r_pref_num`, `r_pref_bool` и `pref(key)` всегда читают актуальные значения — не кешируйте их в переменную на старте, если хотите live-обновление;
- зарегистрируйте `onPrefs(apply)` и перечитывайте параметры внутри `apply`, переприменяя эффект (примеры — `DemoTweaks/Sources/*/SileoLite/main.js`);
- скрипты, которые не регистрируют `onPrefs`, по-прежнему перезапускаются при сохранении конфигурации;
- инжектированные через `// @param` переменные (`var amount = ...`) при live-обновлении тоже переписываются движком, но надёжнее читать `pref('amount')` или `r_pref_*` внутри `onPrefs`-обработчика.

Кнопка **Save** остаётся для явного сохранения, валидации и возврата назад; живое применение не выходит из экрана.

### Проверка сторонних JS-твиков

Проверка перед установкой: Esprima AST, блокировка `eval`/опасного VFS, предупреждения о динамических селекторах и mock-песочница. Она не заменяет тест на устройстве.

### `on_cleanup` — обязательный контракт для изменяющих эффектов

```js
on_cleanup(function() {
  sileo_gravity_stop(); // или ваш r_msg2-вызов, возвращающий исходное состояние
});
```

Cleanup выполняется при выключении, respring/terminate teardown и при смене параметров. Внутри cleanup bridge-вызовы ещё разрешены. Не запускайте из cleanup новые таймеры. Функция должна быть идемпотентной.

## 5. Способы создания визуалов

### 5.1 Встроенные native visual bridge (рекомендуется)

Эти функции применяют реальные изменения SpringBoard; они не рисуют демо-картинку в окне приложения. Каждая возвращает `true/false` и пишет подробную причину в Logs. Все параметры проверяются; при успехе зарегистрируйте cleanup.

| Функция | Параметры | Допустимые значения | Что делает |
|---|---|---|---|
| `sileo_gravity_apply(options)` | `mode`, `strength`, `bounce` | `mode`: `tilt` / `fall` / `shake`; `strength` 0.10–5.0; `bounce` 0–1 | Падение, наклон по CoreMotion (20 Гц) с восходящими shake-импульсами от 0.5 g или shake-toggle иконок Home Screen |
| `sileo_gravity_stop()` | — | — | Снимает behaviors, CoreMotion, таймер и возвращает иконки |
| `sileo_snow_apply(options)` | `density`, `size`, `speed`, `fillScreen` | `density` 8–40; `size` 2–8; `speed` 25–120; `fillScreen` bool | CAEmitter-снег на Home Screen; исправленное направление — сверху вниз по экрану |
| `sileo_snow_stop()` | — | — | Удаляет только свои снежные слои |
| `sileo_icon_shapes_apply(options)` | `shape`, `customMask` | `0` circle, `1` heart, `2` tripleDrop, `3` square, `4` custom; для `4` `customMask` — относительный `image`-путь | Маска на иконки, не меняя сами изображения приложений; custom-маска берёт альфа-канал выбранного PNG, прозрачный фон обязателен |
| `sileo_icon_shapes_stop()` | — | — | Возвращает исходные маски |
| `sileo_icon_orbit_apply(options)` | `speed`, `size`, `range`, `customPNG` | `speed` 2.0–12.0 с; `size` 40–110 pt; `range` 0.30–1.0; `customPNG` — относительный `image`-путь или пусто | Иконка Sileo или `customPNG` в отдельном неинтерактивном окне SpringBoard движется по экрану через две `CABasicAnimation`; `customPNG` заранее нормализуется в 512×512, а размер кадра всегда равен `size` |
| `sileo_icon_orbit_stop()` | — | — | Скрывает окно, отпускает root view и снимает associated session |
| `sileo_anitime_apply(options)` | `animated`, `height`, `offset`, `tint`, `seconds` | bool; `height` 40–200 pt; `offset` −100…+140 pt; `tint` — `#RRGGBB` или пусто | Lock-screen часы AniTime: GIF-цифры FlexClock поверх `CSProminentDisplayView`, анимированные/статические, с секундами и tint |
| `sileo_anitime_stop()` | — | — | Снимает overlay/timer и возвращает нативное отображение времени |
| `sileo_status_clock_apply(options)` | `format` | строка формата даты, например `HH:mm:ss` | Меняет формат времени статус-бара SpringBoard через native date formatter |
| `sileo_status_clock_stop()` | — | — | Возвращает исходный формат времени |
| `sileo_statusbar_colors_apply(options)` | `wifi`, `cellular`, `network`, `battery` | четыре `#RRGGBB` | Меняет цвета элементов статус-бара на Home Screen; battery percentage сохраняет системный вид |
| `sileo_statusbar_colors_stop()` | — | — | Восстанавливает исходную палитру |
| `sileo_island_glow_apply(options)` | `color`, `radius`, `opacity`, `keepVisible` | `#RRGGBB`; radius 1–40; opacity 0–1; bool | Свечение Dynamic Island с сохранением при смене формы. Требует Dynamic Island |
| `sileo_island_glow_stop()` | — | — | Возвращает исходные значения слоёв Island |
| `sileo_sb_layout_apply(options)` | `dockIcons`, `columns`, `rows`, `hideLabels` | Dock 4–7; столбцы 3–7; строки 4–8; bool. Значения — целые | Через native Cyanide SBCustomizer меняет число иконок Dock, сетку Home Screen и при необходимости скрывает подписи. `dockIcons`/`columns`/`rows` выходят из `integer`-полей |
| `sileo_sb_layout_stop()` | — | — | Возвращает Dock 4, сетку 4×6 и видимые подписи; снимает native-хук подписей |
| `sileo_floating_dock_apply(options)` | `showRecent`, `showLibrary` | bool | Экспериментально: включает iPad-style Floating Dock на iPhone через native Cyanide `CHFloatingDock`; опции управляют недавними приложениями и App Library pod |
| `sileo_floating_dock_stop()` | — | — | Возвращает стоковый Dock; при частичном cleanup или прерванной SpringBoard-сессии может потребоваться respring |
| `sileo_cylinder_apply(options)` | `effect` | имя из 71 эффекта, по умолчанию `Cube`; полный список — в Change | Полный движок ios-cylinder/Jinsb из build 49: Lua 5.5.1-скрипт записывается в Core Animation keyframes и устанавливается в SpringBoard через RemoteCall/UIUpdateLink |
| `sileo_cylinder_stop()` | — | — | Снимает keyframes и возвращает обычный скролл страниц; при недоступном RemoteCall cleanup запоминается/повторяется, выключенный пакет получает force-stop |

Для `tilt` и `shake` нужен CoreMotion внутри SpringBoard. Если CoreMotion недоступен, `tilt` оставляет обычную физику (и сообщает об этом), `shake` вернёт `false`. Если в момент `sileo_gravity_stop()` RemoteCall отсоединён, приложение запоминает отложенный cleanup и повторяет его после следующего подключения; при выключенном пакете stale-эффект снимается force-stop.

AniTime использует native `AnimeClock.h` из Larp: ищет `CSProminentDisplayView`/`CSProminentTimeView` в окнах SpringBoard, накладывает GIF-цифры FlexClock и обновляет их таймером, не меняя дату системы. Эффект виден на Lock Screen; после применения заблокируйте телефон. `on_cleanup` обязателен; при отсоединённом RemoteCall cleanup запоминается и повторяется после reconnect, а выключенный пакет получает force-stop. Для `sileo_anitime_apply` нужны классы приватного lock-screen UI iOS 27; если Apple их уберёт, функция честно вернёт ошибку.

`sileo_status_clock_*`, `sileo_statusbar_colors_*` и `sileo_island_glow_*` используют native-код Larp из `NativeTweaks.m`/`StatusBarLive.h`. `Island Glow` требует Dynamic Island и восстанавливает `shadowColor/shadowOffset/shadowRadius/shadowOpacity` и presentation-состояние; `Status Bar Colors` перекрашивает слои на Home Screen, а battery percentage не трогает. Все три cleanup тоже откладываются при отсоединённом RemoteCall и повторяются после reconnect.

`sileo_sb_layout_*` — отдельный путь через Cyanide `CHSBCustomizer`, включённый в target Sileo-lite. В manifest **SpringBoard Layout** поля `dockIcons`, `columns`, `rows` объявлены как `integer`, поэтому ввод `5.33`/`6.78` отклоняется до native-вызова; сам bridge дополнительно приводит значения к диапазонам SBCustomizer и не маскирует дробное число. `hideLabels` включает native-хук `_shouldShowLabel`; stop восстанавливает исходный IMP и стоковую раскладку. Cleanup, не выполненный при отсоединённом RemoteCall, запоминается; при подключении выключенного пакета вызывается force-stop. Как и для остальных native-эффектов, применённые изменения SpringBoard могут оставаться до respring, а live-проверка на конкретной версии iOS обязательна перед публикацией.

`sileo_floating_dock_*` использует уже включённый в target `CHFloatingDock.m` (порт hxhlb/cyanide Banana через Cyanide). Это более инвазивный native-путь, чем SBCustomizer: он патчит capability gates SpringBoard, создаёт `SBFloatingDockController` и меняет App Library preference. `apply` возвращает `true` только после создания/восстановления контроллера; `showRecent`/`showLibrary` применяются через `ch_floatingdock_set_options`. Пакет помечен **experimental**; `on_cleanup` и force-stop вызывают `ch_floatingdock_stop`, а при частичном cleanup ожидается ручной respring. Live-проверка apply/cleanup на текущей iOS 27.2.1 ещё не выполнена.

`sileo_cylinder_*` в build 49 — не простой поворот слоёв, а полный порт движка ios-cylinder из Jinsb: `cylinder.m`, `cylinder_recorder.m`, встроенный Lua 5.5.1 и `CylinderScripts.json` (74 записи: 62 эффекта и 12 include-модулей). `sileo_cylinder_apply({effect:"Cube"})` запускает запись/запекание и установку; всего доступен 71 эффект. Анимации потом проигрывает сам SpringBoard, поэтому эффект остаётся после ухода приложения в фон. Это не SpringBoard-инъекция и не Jinsb assembly-runtime; per-display/автоматический re-apply драйвера Jinsb не перенесён, поэтому после изменения раскладки Home Screen эффект может потребовать повторного включения. Live в build 49 проверены `Cube` и `ViktorX11/Turn` (apply и stop); остальные 69 эффектов не проверялись по отдельности.

Пример Gravity:

```js
(() => {
  var applied = sileo_gravity_apply({
    mode: r_pref_str("mode"),
    strength: r_pref_num("strength"),
    bounce: r_pref_num("bounce")
  });
  if (!applied) return; // Logs: sileo_gravity_apply -> failed: ...
  on_cleanup(function() { sileo_gravity_stop(); });
})();
```

Manifest для него: `"activation": "persistent"`, `"background": "persist"`, `mode` типа `picker` с `["tilt","fall","shake"]`, `strength`/`bounce` типа `slider`. Полностью — `DemoTweaks/Sources/Gravity/SileoLite/`.

Snow:

```js
(() => {
  var applied = sileo_snow_apply({
    density: r_pref_num("density"), size: r_pref_num("size"),
    speed: r_pref_num("speed"), fillScreen: r_pref_bool("fillScreen")
  });
  if (applied) on_cleanup(function() { sileo_snow_stop(); });
})();
```

Icon Shapes:

```js
(() => {
  var ids = { circle: 0, heart: 1, tripleDrop: 2, square: 3, custom: 4 };
  var shapeName = r_pref_str("shape") || "circle";
  var applied = sileo_icon_shapes_apply({
    shape: ids[shapeName],
    customMask: shapeName === "custom" ? r_pref_str("customMask") : ""
  });
  if (applied) on_cleanup(function() { sileo_icon_shapes_stop(); });
})();
```

Manifest Icon Shapes 1.1.0: picker `shape` со значениями `circle`, `heart`, `square`, `custom` и поле `customMask` типа `image`. Для `custom` выберите PNG с прозрачным фоном: маска использует alpha-канал. Исходные изображения приложений и подписи не заменяются; `on_cleanup` возвращает исходные маски.

Icon Bounce удалён из публичного набора и исходников `DemoTweaks` в build 13; его native-код остался только в upstream Larp-дереве и не подключён к JS bridge. Cylinder возвращён в build 49 как полный порт движка ios-cylinder (см. выше). Актуальный полный список примеров — `DemoTweaks/Sources`.

Плавающая иконка Sileo:

```js
(() => {
  var applied = sileo_icon_orbit_apply({
    speed: r_pref_num("speed"), size: r_pref_num("size"), range: r_pref_num("range"),
    customPNG: r_pref_str("customPNG")
  });
  if (applied) on_cleanup(function() { sileo_icon_orbit_stop(); });
})();
```

Пустой `customPNG` использует `AppIcon60x60` приложения. Непустой — берёт нормализованный 512×512 PNG из app-контейнера; источник передаётся в SpringBoard как PNG и двигается по двум синусоидальным траекториям с разными периодами. Окно имеет `userInteractionEnabled = false` и не перехватывает касания. В manifest Orbit 1.1.0 появилось поле `customPNG` типа `image`; пример и значения по умолчанию — в `DemoTweaks/Sources/SileoOrbit/SileoLite/`.

AniTime (lock-screen character clock):

```js
(() => {
  var applied = sileo_anitime_apply({
    animated: r_pref_bool("animated"),
    height: r_pref_num("height"),
    offset: r_pref_num("offset"),
    tint: r_pref_bool("tintEnabled") ? r_pref_str("tint") : "",
    seconds: r_pref_bool("seconds")
  });
  if (applied) on_cleanup(function() { sileo_anitime_stop(); });
})();
```

Manifest AniTime: `persistent`, `background: persist`, поля `animated`, `seconds`, `height` (40–200), `offset` (−100…+140), `tintEnabled`, `tint` (`color`). GIF-ресурсы FlexClock лежат внутри app bundle в `FlexClock/`; сторонние пользовательские GIF не поддерживаются. Полный manifest — в `DemoTweaks/Sources/AniTime/SileoLite/`.

Status Clock, Status Bar Colors и Island Glow (новые в build 13):

```js
(() => {
  // Status Clock: формат времени статус-бара.
  var clock = sileo_status_clock_apply({ format: r_pref_str("format") });
  if (clock) on_cleanup(function() { sileo_status_clock_stop(); });

  // Status Bar Colors: цвета Wi‑Fi / cellular / network / battery.
  var colors = sileo_statusbar_colors_apply({
    wifi: r_pref_str("wifi"), cellular: r_pref_str("cellular"),
    network: r_pref_str("network"), battery: r_pref_str("battery")
  });
  if (colors) on_cleanup(function() { sileo_statusbar_colors_stop(); });

  // Island Glow: требует Dynamic Island.
  var glow = sileo_island_glow_apply({
    color: r_pref_str("color"), radius: r_pref_num("radius"),
    opacity: r_pref_num("opacity"), keepVisible: r_pref_bool("keepVisible")
  });
  if (glow) on_cleanup(function() { sileo_island_glow_stop(); });
})();
```

Manifests: `StatusClock` — текстовое поле `format`; `StatusBarColors` — четыре `color`-поля; `IslandGlow` — `color`, `radius` (slider 1–40), `opacity` (slider 0–1), `keepVisible` (toggle). Все три помечены `background: persist` и требуют Runtime. Island Glow работает только на устройствах с Dynamic Island; на остальных native-функция вернёт ошибку. Полные примеры — в `DemoTweaks/Sources/{StatusClock,StatusBarColors,IslandGlow}/SileoLite/`.

Не запускайте несколько конфликтующих эффектов на одних и тех же слоях без необходимости. Штатные примеры применяют и снимают каждый эффект отдельно.

### 5.2 Свой визуал через RemoteCall (advanced)

Native bridge — не потолок. Всё, что доступно Objective-C runtime в SpringBoard, можно вызвать через `r_class`/`r_msg2`. Таким способом можно, например, открыть URL или изменить системный view. Для собственного эффекта:

1. Найдите классы/селекторы в SpringBoard.
2. Примените изменение через `r_msg2`/`r_msg2_main`.
3. Сохраните исходные значения (frame/transform/alpha/mask/behavior).
4. В `on_cleanup` восстановите их.
5. Используйте `background: persist`, только если эффект живёт после уничтожения RemoteCall.
6. Проверьте на конкретной iOS; private API могут измениться между сборками.

Пример one-shot:

```js
(() => {
  var ui = r_class("UIApplication");
  var app = r_msg2_main(ui, "sharedApplication", "0x0", "0x0", "0x0", "0x0");
  var url = r_msg2(r_class("NSURL"), "URLWithString:", r_nsstr(r_pref_str("url")), "0x0", "0x0", "0x0");
  var opts = r_msg2(r_class("NSDictionary"), "dictionary", "0x0", "0x0", "0x0", "0x0");
  if (app !== "0x0" && url !== "0x0") {
    r_msg2_main(app, "openURL:options:completionHandler:", url, opts, "0x0", "0x0");
  }
})();
```

Такой скрипт должен быть `activation: action`; он не хранит постоянный switch.

Не создавайте `UIAlertController` из SpringBoard через текущий мост: в live-тестах это перезапускало SpringBoard. Для открытия приложений используйте подтверждённый `openURL:options:completionHandler:`.

### 5.3 Безопасность и границы визуалов

- Native bridge — это проверенный код в приложении, который вызывает SpringBoard. Пользовательские `.dylib` в SpringBoard не загружаются.
- Native plugin ABI 1 загружает `.dylib` только в процесс Sileo-lite (см. [`NATIVE_PLUGINS.md`](NATIVE_PLUGINS.md)). Это не MobileSubstrate и не SpringBoard-инъекция; код плагина имеет права приложения и не песочнится.
- `dz_zero_system_file_page` намеренно отключён и блокируется анализом.
- Static analysis и sandbox — оценки, не антивирус. Они не гарантируют отсутствие визуального бага или panic.
- После respring/перезагрузки SpringBoard обычно возвращает стоковые иконки/эффекты; не рассчитывайте, что эффект «переживёт» respring.
- Приложение не делает respring автоматически. Он доступен только как явное действие в System Console.

### 5.4 Перетаскивание объекта на SpringBoard

В документации есть готовый RemoteCall-only рецепт: объект создаётся как настоящий `UIWindow` **в SpringBoard**, а перетаскивание делает `UIPanGestureRecognizer` на его заголовке. Приложение-разработчик не получает touch-события SpringBoard напрямую, поэтому оно опрашивает `state` и `translationInView:` жеста через RemoteCall и двигает окно через `setCenter:`. Объект не нужно инжектировать в SpringBoard и не нужен `dlopen`/SPTM.

Практический пример — открыть два приложения как перетаскиваемые окна:

```js
var ok = sileo_milkyway_apply({
  apps: "com.apple.mobilesafari|Safari\ncom.apple.mobilemail|Mail",
  scale: 0.72,
  radius: 18
});
if (!ok) log("SpringBoard drag host is unavailable");

on_cleanup(function () {
  sileo_milkyway_stop();
});
```

Требования manifest: `"runtime": "javascript"`, `"background": "persist"`, permissions `["remote-call", "configuration", "milkyway-windows"]`, build Sileo-lite не ниже 42. Жизненный цикл: применяется только вручную включённым persistent-твиком, находится на Home Screen, перетаскивается за заголовок, закрывается `×`; `sileo_milkyway_stop()` или выключение пакета закрывает окна. Пока окна открыты, нужен беззвучный background keep-alive, иначе iOS усыпит приложение и polling остановится. Это осознанно более рискованный режим, чем обычные визуалы, у которых RemoteCall отсоединяется в фоне.

Готовая упаковка и ограничения:

- Пакет-пример — `com.hayaralv.demo.milkyway` (`DemoTweaks/Sources/MilkyWay`);
- полный контракт API и устройство кода — раздел 5.5 ниже;
- на 2027-01-01 live-тест не пройден: окна требовали стабилизации, последний unsafe-сценарий дал panic 80 и Safe Mode. Пользователь отдельно отложил MilkyWay; не публиковать его как стабильный твик.
- Произвольный `UIView`/иконку сейчас нельзя передать в этот bridge: он принимает только app scenes. Для другого объекта нужен отдельный native bridge в SpringBoard или будущая SpringBoard/SPTM-инъекция; не выдавайте пример за универсальный drag-API.

### 5.5 MilkyWay Windows

`sileo_milkyway_apply({ apps, scale, radius })` открывает до четырёх приложений как плавающие окна SpringBoard; `sileo_milkyway_stop()` закрывает их. `apps` — строки `bundleID|Отображаемое имя` через `\n`. Окно перетаскивается за заголовок: приложение опрашивает pan-жест в SpringBoard через RemoteCall и двигает `UIWindow`; код в SpringBoard не инжектируется, SPTM не используется. Пакет `com.hayaralv.demo.milkyway` использует `background: persist` и на время окон удерживает RemoteCall беззвучным audio keep-alive — это осознанное исключение из обычного background teardown. Подробный контракт, ограничения и чек-лист — в разделах 5.4–5.5 и в документации модуля `CHMilkyWay`.

Современный namespace: `SystemUI.milkyway.apply(options)`, `stop()`, `available()`, `windows` (4), `resize(index, x, y, w, h)`, `focus(index)`, `close(index)`, `open(index)`, `minimize(index, true/false)`. Resize меняет реальный frame окна и host view живой `FBScene`; `focus` делает окно key (для клавиатуры); `close` освобождает FBScene только выбранного слота, оставляя оболочку окна; `open` повторно размещает сцену в этом слоте, не затрагивая остальные окна; `minimize` сворачивает окно в перетаскиваемую pill и восстанавливает сохранённый frame. В заголовке показывается настоящая иконка установленного приложения, кнопка `–` сворачивает окно, тап по заголовку pill возвращает его. Кнопка `×` и `close(index)` освобождают `FBScene`/host view; `stop()` закрывает все окна. Live-проверка на iPhone SE 2/Air ещё не выполнена.

## 6. Сборка, установка и репозиторий

### 6.1 Сборка `.deb`

```sh
python3 Tools/build_sileolite_deb.py DemoTweaks/Sources/Gravity \
  build/package-output/DemoGravity-2.0.1.deb --depends "firmware (>= 27.0)"
```

С зависимостью из библиотеки:

```sh
python3 Tools/build_sileolite_deb.py MyTweak MyTweak-1.0.0.deb \
  --depends "firmware (>= 27.0), com.example.library (>= 1.0.0)"
```

`Package` и `Version` в `control` должны совпадать с `id`/`version` манифеста. Сборщик проверяет это сам; при ручной упаковке — проверьте.

### 6.2 Установка

- **Встроенный источник:** `Sileo-lite Library` уже добавлен в приложение и указывает на `https://hayaralv.github.io/Sileo-lite/repo/`. Он обновляется при старте. Пакеты устанавливаются обычным UI Sileo/lite после app install — `.deb` не входят в IPA. Вкладка **Packages** и категории репозитория показывают каталог и установленные пакеты; один и тот же пакет не дублируется. Поведение Install/Update/Replace и Update All зависит от **Settings → Sileo-lite → Tweak Activation**: режим `Sileo install queue` (по умолчанию) отправляет действие в оригинальный queue-попап с Confirm, режим `Package card switches` применяет его сразу и включает твики вручную. Pending-действия других типов сохраняются в обоих режимах.
- **Локальный файл:** **Import Local .deb** в **Packages** или **Settings → Sileo-lite**, либо AirDrop/Share. Файл проходит SHA-256, manifest (или синтез для обычного `.deb`), анализ и mock-песочницу.
- **Локальный файл при активной очереди:** Install/Replace остаётся доступным, если пакет не `Blocked` и не идёт другая транзакция. После успешной установки AppModel убирает из очереди только действия для изменившихся пакетов; остальные пункты остаются. Поэтому локальный импорт больше не требует предварительно чистить очередь.
- **Репозиторий — единственный путь поставки визуалов.** Старые one-shot Open Settings/Open Safari, test fixtures Lumen/Aurora и демо Icon Bounce удалены из публикации и исходников. Cylinder возвращён в build 49 уже как полный движок и исключён из retired-списка. Установленные ранее пакеты удалённых ID автоматически удаляются при bootstrap, а queue-действия для исчезнувших пакетов отбрасываются.

**Активация после установки.** Установленные твики не включаются автоматически: `AppModel.apply` больше не вызывает auto-enable. Локальный `.deb`/`.js` всегда ставится с `enabled=false`, включая повторный импорт поверх ранее включённого пакета. Включите твик вручную switch-ом в карточке пакета. Обновления из репозитория сохраняют ранее выбранное состояние `enabled`; one-shot action-твики не запускаются автоматически.

В **Settings → Sileo-lite → All Tweaks** одна строка управляет всеми установленными persistent JS-твиками. **Disable All Tweaks** требует подтверждения и работает даже при нездоровом RemoteCall: в этом случае сохраняются только `enabled=false`, а native cleanup откладывается до следующего успешного подключения/ручного respring. **Enable All Tweaks** требует живого Runtime и проходит каждый пакет через тот же health-check и журнал, что и одиночный switch; частичные ошибки перечисляются пользователю, а не скрываются. Это явное массовое действие, а не автоматическое включение после краха.

После установки:

- persistent-твик после установки находится в `Stopped`; включите его switch в карточке пакета во вкладке **Packages**. Успешный локальный импорт также оставляет пакет выключенным;
- action-твик не имеет `enabled`, запускайте **Run**;
- **Change** в карточке пакета открывает `config`; при сохранении работающий persistent-твик перезапускается, а параметры живых слайдеров передаются через `onPrefs`;
- все установленные JS-твики открываются во вкладке **Packages**; switch/Run и **Change** — в карточке пакета.

## 7. Публикация в библиотеку

Публичная страница: [hayaralv.github.io/Sileo-lite/](https://hayaralv.github.io/Sileo-lite/). Источник: `site/`; каталог, `welcome.json` и `repo/Packages` собираются генератором.

1. Добавьте исходник в `DemoTweaks/Sources/` с `SileoLite/manifest.json` и `main.js`.
2. Добавьте его в `PACKAGES` в `Tools/build_library_site.py`:

```python
("MyEffect", "DemoMyEffect", "Visual", ["home-screen", "fade"]),
```

3. Запустите:

```sh
python3 Tools/build_library_site.py
```

Генератор сам соберёт `.deb` из исходника во временный каталог через `Tools/build_sileolite_deb.py` с `Depends: firmware (>= 27.0)`, сверит `control` с манифестом, посчитает SHA-256, скопирует пакет в `site/library/` и `site/repo/debs/`, обновит `library.json`, `repo/Packages` и список пакетов на `repo/index.html`. Публикуются только явно перечисленные persistent JavaScript-визуалы; `DemoTweaks/Packages/` и намеренно опасные test fixtures туда не попадают.

4. Опубликуйте `site/` в `gh-pages`:

```sh
stage=$(mktemp -d)
cp -R site/. "$stage"/
cd "$stage"
git init --object-format=sha256 -b gh-pages
git add -A && git commit -m "Publish Sileo-lite Library"
git push --force https://github.com/HayaraLV/Sileo-lite.git gh-pages
```

5. Проверьте `welcome.json`, `library.json`, `repo/Packages` и `.deb` по HTTPS. Приложение автоматически подхватит обновлённые `welcome.json`/`library.json` при следующем запуске; для новых пакетов в источнике нужно обновить Sources.

Встроенный источник неподписанный (Debian `Packages`) и использует HTTPS-пиннинг. При обновлении встроенной библиотеки её digest пере-пинится автоматически, чтобы новые визуалы не скрывались за устаревшим pin; пользовательский JSON-источник со встроенными inline-скриптами (`packages[].script`) пере-пинится автоматически, потому что скрипты входят в сам индекс; остальные пользовательские источники при смене digest без подписи становятся Unknown. Для Verified нужен Ed25519-подписанный JSON-индекс и закреплённый public key; генератор сайта этого пока не делает.

Публичный каталог текущей ветки (59 пакетов) содержит 13 визуалов Sileo-lite: восемь исходных (Gravity, Snow, Icon Shapes, Sileo Orbit, AniTime, Status Clock, Status Bar Colors, Island Glow), **SpringBoard Layout**, **Floating Dock**, **MilkyWay Windows**, **Liquid Glass (Solarium)** и **Cylinder 2.0.0**, а также 45 портов и Cask 3. Liquid Glass (Solarium) имеет range-гейт `">=67"`, Cask 3 — `">=66"`, Cylinder — `">=49"`; три остальных новых визуала и порты — `">=45"`. Icon Bounce остаётся удалённым; Cylinder восстановлен как полный порт движка.

## 8. Проверка и отладка

1. **Security & Verification** в карточке пакета: SHA-256, manifest, runtime, анализ, mock-песочница.
2. **Logs** (Settings → Sileo-lite → Logs): смотрите `sileo_* -> ok/failed: reason` и JS-логи. Native visual bridge печатает подробную причину.
3. **Runtime** (меню аватара): состояние Kernel R/W и RemoteCall. **Packages**: switch/Run твика в карточке пакета, **Change** — парсинг и сохранение конфигурации.
4. **Live Sandbox** (карточка установленного persistent-твика → Verification & Live Sandbox): 45-секундный изолированный запуск одного твика с автоотключением и фиксацией panic/respring/interrupted. См. [`SANDBOX.md`](SANDBOX.md). Он не предотвращает kernel panic и не заменяет визуальную проверку.
5. Live-тесты (iPhone, opt-in). **Перед `xcodebuild test` обязательно**: выключить все твики, отключить Runtime и auto-start, дождаться `RemoteCall suspended for background`, закрыть приложение; тестовый runner нельзя устанавливать поверх активного RemoteCall/твиков — это вызывало `sbflush` panic (на 2027-01-02 счётчик `panic-*` — **85**, последний инцидент записан в `TESTING.md`). Для одной лишь компиляции используйте `build-for-testing` без установки runner. С build 59 автозапуск Runtime по умолчанию выключен; включённый вручную auto-start по-прежнему требует teardown перед тестами. Подробный безопасный порядок — в [`TESTING.md`](TESTING.md).

```sh
TEST_RUNNER_SILEO_LIVE_TWEAK_DEMO=1 xcodebuild -project Sileo-lite.xcodeproj \
  -scheme Sileo-lite -configuration Debug \
  -destination 'platform=iOS,id=<DEVICE_UDID>' \
  -derivedDataPath /tmp/SileoLiteDeviceDerived -allowProvisioningUpdates test
```

Обычный прогон изменённого кода (исторический Debug build 13 перед bump версии): **58 выполнено, 13 live-тестов пропущено, 45 прошло**. Live-набор покрывает: `ds_run`/libkrw, RemoteCall, `openURL` в Safari, background/foreground carrier, реальный respring, Gravity, AniTime, Sileo Orbit с custom PNG и без него, Snow, Icon Shapes (включая square/custom PNG-маску), Status Clock, Status Bar Colors, Island Glow, сохранение эффекта при RemoteCall suspension, отложенный cleanup Gravity/AniTime после background и гонку connect↔suspend. Для build 14 добавлен unit-тест миграции настройки `testTweakActivationSettingMigratesAndDefaultsToQueue`; UI очереди и авто-активация проверены логикой, без отдельного live-прогона. Повторный test-прогон build 14 не выполнялся после `sbflush` panic 61, возникшей при установке тестового хоста поверх активного RemoteCall. Для текущей ветки после v1.3.0 `build-for-testing` успешен; live-проверка новых safety/SBLayout/Floating Dock-функций на устройстве ещё не выполнена.

**Внимание:** `testLiveRespringTearsDownBeforeShowingPayload` — destructive: он реально показывает WebKit respring payload. `xcodebuild` при этом может завершиться с потерей runner; проверяйте логи и `panic-full` на устройстве. Для обычной проверки запускайте отдельные безопасные live-тесты.

`testLiveZOpenURLThroughSpringBoard` выводит Safari вперёд и оставляет тестовый хост в фоне. Он специально переименован, чтобы выполняться последним в live-наборе: не запускайте kernel/RemoteCall-тесты после него. Полный недеструктивный live-прогон build 13 (Safari последним, destructive respring исключён): **56 тестов, 0 падений**.

Для ручного background-теста в Debug можно запустить приложение с env `SILEO_DEBUG_AUTOSTART_RUNTIME=1` (автозапуск Kernel R/W + RemoteCall), затем вывести его в фон через Safari. `SILEO_DEBUG_SHOW_PACKAGES=1` выбирает вкладку Packages, `SILEO_DEBUG_REFRESH_SOURCES=1` вызывает настоящий refresh Sources, `SILEO_DEBUG_OPEN_LOCAL_DEB=<filename>` открывает review файла из Documents, `SILEO_DEBUG_INSTALL_LOCAL_DEB=<filename>` автоматически проверяет, устанавливает и включает файл из Documents через штатную транзакцию (только для live-теста), `SILEO_DEBUG_REMOVE_PACKAGES=<id,id>` удаляет перечисленные временные пакеты через штатную транзакцию после 30-секундной паузы, `SILEO_DEBUG_APPLY_UPDATES=1` вызывает Update All, `SILEO_DEBUG_INSTALL_FROM_REPO=<id>` устанавливает из репозитория, `SILEO_DEBUG_REPO_COUNT=1` логирует число пакетов категории Tweaks, `SILEO_DEBUG_APPLY_REMOVALS=1` применяет pending removals, `SILEO_DEBUG_RUNTIME_PREFLIGHT=1` дважды проверяет идемпотентный preflight, `SILEO_DEBUG_ALT_ICON=<key|stock>` меняет иконку. В Release эти env отсутствуют. Не убивайте процесс с активным RemoteCall: SIGKILL может дать `sbflush` panic. Для hold-оверлея сначала снимите hold штатно (`backgroundHold(false)` или выключение пакета), затем дождитесь `RemoteCall suspended for background`.

## 9. Lifecycle визуального твика

- `background: persist`: при уходе в Home Screen app становится background, RemoteCall и carrier безопасно освобождаются, но SpringBoard-эффект остаётся. Native CoreMotion/CAEmitter/CAAnimation/UIDynamics работают внутри SpringBoard и не требуют живого приложения.
- При возврате в приложение carrier/RemoteCall пересоздаются; JS-engine persistent-твика остаётся и не запускается заново.
- При выключении switch-ом или смене параметров выполняется `on_cleanup` → stop, затем (при необходимости) повторный apply.
- Если RemoteCall был отсоединён после background, перед `on_cleanup` выполняется переподключение; при неудаче cleanup для Orbit, Gravity, AniTime, Snow, Icon Shapes, Status Clock, Status Bar Colors, Island Glow, SpringBoard Layout и Floating Dock запоминается и повторяется после следующего соединения. При connect с выключенным/удалённым пакетом старый overlay/эффект снимается принудительно. `RemoteCallBridge` дополнительно сериализует `connect()`/`suspendForBackground()`: новый connect во время background-цикла отклоняется, а suspend ждёт уже идущую инициализацию до 10 секунд. Это устраняет `Session initialization failed` после быстрого возврата в приложение, из-за которого выключение Gravity/AniTime не доходило до SpringBoard.
- При respring/terminate Sileo-lite останавливает persistent-твики до teardown; после respring SpringBoard возвращает стоковое состояние.
- Если приложение убито из app switcher, `on_cleanup` не выполнится; native-эффект может сохраняться до respring. Для Gravity `shake`-режим позволяет вернуть иконки встряхиванием.

### Аварийный запуск и журнал сбоя

`RuntimeFailureGuard` пишет `Application Support/SileoLite/failure-state.json` **до** запуска Runtime, auto-restore и опасных изменений пакета. В записи есть boot time, состояние (`running`/`suspended`/`cleanExit`), текущая операция, последний запущенный/изменяемый твик и список включённых persistent-твиков. На следующем запуске:

- изменение boot time при активном Runtime трактуется как **panic или принудительная перезагрузка**; подозреваемый — последний твик перед операцией;
- возврат после аварийно завершившегося процесса с тем же boot time и состоянием `running` трактуется как **respring/неожиданное завершение**;
- штатный background (`suspended`) и явный `cleanExit` перед respring/relaunch не считаются сбоем.

При срабатывании выполняется **аварийный запуск**: все включённые установленные твики получают `enabled=false`, auto-start Runtime и автоматическая очистка пакетов пропускаются, запускается alert с причиной, подозреваемым и числом отключённых твиков. Уже применённые native-эффекты могут оставаться до respring; приложение не вызывает его автоматически. Детектор не является доказательством причины: конкретный твик — последний известный кандидат, а не криминалистический вывод. Форсированное завершение приложения из app switcher и respring при пакете, который уже находился в штатном background, по boot time не отличить от нормального возврата; для таких случаев остаются ручной **Disable All Tweaks** и cleanup-контракты.

После аварийного запуска не включайте все твики сразу: проверьте **Logs**, затем включайте по одному через карточку пакета. **All Tweaks** и аварийный запуск — разные механизмы: первый является явным решением пользователя, второй автоматически защищает следующий старт.

## 10. Исходники и лицензии

- `DemoTweaks/Sources/{Gravity,Snow,IconShapes,SileoOrbit,AniTime,StatusClock,StatusBarColors,IslandGlow,SBLayout,FloatingDock,MilkyWay,Cylinder}/SileoLite/` — manifest и JS-примеры.
- `Sileo-lite/Sources/Larp-iOS-main/lara/Customization/NativeTweaks.m`, `Gravity.h`, `GravityMotion.h`, `AnimeClock.h`, `HomeSnow.h`, `IconShapes.h`, `SnowAppearance.*`, `IconShapeArtwork.*`, `Clock.*` — upstream Larp native visual core, перенесённый в target.
- `Sileo-lite/Sources/Larp-iOS-main/lara/classes/TweakLoader.m` + upstream `tweaks/` — исходный native-код Larp; экспериментальные Icon Bounce больше не публикуется. Полный Cylinder-движок и Lua 5.5.1 лежат отдельно в `Sileo-lite/Sources/ios-cylinder-main/Cyanide/tweaks/` и подключены к `CHRemote` через `SileoLiteCylinderCompat.h`.
- `Sileo-lite/Engine/lara/classes/cyanide_home/CHRemote.*` — RemoteCall helper для native-кода.
- `Sileo-lite/Engine/lara/classes/cyanide_home/CHSBCustomizer.m` — native SBCustomizer, доступный только через `sileo_sb_layout_*`; заголовок и объявления в `CHome.h`.

Gravity основан на Julio Verne's Gravity и Cyanide; Snow/Icon Shapes — на исходниках Larp-iOS/Cyanide; Status Clock/Status Bar Colors/Island Glow используют native-код Larp. AniTime использует Larp `AnimeClock.h` и GIF-арт FlexClock (tr3tol); концепция имени AniTime — yandevelop. Полные списки авторов и лицензии — в [`CREDITS.md`](CREDITS.md), `README.md` и LICENSE-файлах upstream.

## 11. Чек-лист перед публикацией твика

- [ ] `id`/`version` манифеста совпадают с `control`.
- [ ] `activation` выбран осознанно (`action` для одного действия, `persistent` для состояния).
- [ ] Для визуала выбран `background: persist` и зарегистрирован `on_cleanup`.
- [ ] Для интерактивного фонового оверлея выбран `background: hold`, закрытие вызывает `backgroundHold(false)`, а `on_cleanup` снимает окна и таймеры.
- [ ] Параметры вынесены в `config`; цвета используют `color`, размеры — `slider`, счётчики — `integer` (без дробных значений).
- [ ] Пакет проходит PackageManager-тест, SecurityAnalyzer и mock-песочницу.
- [ ] Live-тест на iPhone подтверждает реальное применение и восстановление.
- [ ] После теста нет новых `panic-full-*.ips`, SpringBoard/устройство остаются booted.
- [ ] Пакет добавлен в `Tools/build_library_site.py`, сайт пересобран и опубликован.
- [ ] README/Docs/ROADMAP обновлены; инструкции опубликованы, IPA и тег не публикуются в закрытом тесте.

---

# Приложение A. Интерактивные JS-оверлеи в фоне

Статус: **2.0.0 RRC (build 50); режим введён в build 47**. Проверен на физическом iPhone 14 Pro (iOS 27.2.1). Это не SpringBoard-инъекция и не универсальный фоновый демон: удержание работает, пока жив процесс Sileo-lite.

## A.Зачем нужен `background: "hold"`

Обычный persistent JS-твик выполняется в процессе Sileo-lite. Для `background: restore` приложение при уходе в фон останавливает движок, уничтожает RemoteCall и приостанавливает carrier. Для `background: persist` native-эффект остаётся в SpringBoard, но JS-таймеры и опрос через RemoteCall останавливаются.

Если оверлею нужно **реагировать на палец и двигаться на Home Screen или поверх другого приложения**, его JS-цикл должен продолжать работать. Для этого manifest явно включает:

```json
{
  "runtime": "javascript",
  "activation": "persistent",
  "background": "hold"
}
```

Без `background: "hold"` скрипт остаётся foreground-only. Одного наличия `every()`/`after()` или нативного окна в SpringBoard недостаточно.

| `background` | Native-эффект в SpringBoard | JS-таймеры и RemoteCall в фоне | Когда использовать |
|---|---|---|---|
| `restore` (по умолчанию) | Снимается через `on_cleanup` | Останавливаются | Обычные изменения, не требующие фона |
| `persist` | Остаётся | Останавливаются | Анимации и визуалы, которые рисует сам SpringBoard |
| `hold` | Остаётся | **Продолжают работать** | Интерактивные оверлеи: drag, кнопки, запуск приложений |

`hold` — осознанно более дорогой режим: включается беззвучный audio keep-alive, приложение и RemoteCall остаются активны в фоне, расход батареи выше. Не ставьте его обычным визуальным эффектам.

## A.Контракт скрипта

При включении пакета Sileo-lite сам берёт hold. Закрывать оверлей нужно штатно:

```js
function closeOverlay() {
  removeViewsAndStopTimers();     // ваша очистка
  backgroundHold(false);          // запрос на снятие hold
}

on_cleanup(function() {
  removeViewsAndStopTimers();
  // hold снимет TweakRuntimeManager; повторный вызов не обязателен
});
```

- `backgroundHold(true)` — запросить/подтвердить hold. Возвращает `true`, если пакету разрешён `background: "hold"` и беззвучная аудиосессия работает; иначе `false`.
- `backgroundHold(false)` — запросить снятие hold. Возвращает `true`, если запрос принят. В фоне перед снятием Sileo-lite сначала безопасно отключает RemoteCall/carrier и только потом останавливает аудиосессию.
- Если `backgroundHold(false)` вызван на переднем плане, hold снимается сразу. При следующем уходе в фон движок остановится штатно.
- **Не вызывайте `false` и сразу `true` в одном тике без необходимости**: освобождение из фона выполняется асинхронно через main queue.
- Пока пакет включён, автодержание восстанавливается при запуске движка. При выключении пакета `TweakRuntimeManager` вызывает `on_cleanup` и снимает owner.

Примеры manifest и закрытия окна находятся в `DemoTweaks/Sources/Ports` (окна создаются через RemoteCall) и в [`TWEAK_AUTHORING.md`](TWEAK_AUTHORING.md).

## A.Что происходит по шагам

1. Пользователь включает пакет с `background: "hold"`.
2. `TweakRuntimeManager` до первого выполнения скрипта берёт именованный audio-hold `tweak:<packageID>`.
3. При уходе в фон Sileo-lite сохраняет только `.persist`-эффекты и `.hold`-пакеты с живым owner. Остальные движки останавливаются с `on_cleanup`.
4. Если активен хотя бы один `.hold`, приложение не вызывает `RemoteCall suspend`: JS-таймеры и опрос SpringBoard продолжают работать. В Logs появляется `Interactive background hold active; keeping RemoteCall/carrier alive`.
5. Снятие hold:
   - **штатное выключение пакета** — `on_cleanup`, освобождение owner; при следующем фоне carrier приостанавливается;
   - **`backgroundHold(false)` в фоне** — сначала `RemoteCall suspend`, затем освобождение аудиосессии; в Logs: `Interactive overlay released background hold; suspending RemoteCall/carrier`;
   - **потеря/отказ аудиосессии** — приложение не считает hold активным и уходит в обычный безопасный background teardown.
6. При возврате в приложение существующий RemoteCall продолжает работать. Повторный `ds_run()` не выполняется.

Hold общий для владельцев. У MilkyWay отдельный owner `milkyway`; если одновременно открыт JS-оверлей, освобождение одного владельца не отключает фон, пока держится другой. Пока пакет включён, hold автоматически возвращается после успешного перезапуска движка.

## A.Диагностика

В `Library/Application Support/SileoLite/logs.jsonl` и приложения Logs ищите:

- `Interactive background hold active` — owner взят, аудиосессия работает;
- `Interactive background hold unavailable` — аудио не запустилось; пакет продолжит работать только на переднем плане;
- `Interactive background hold active; keeping RemoteCall/carrier alive` — приложение в фоне удерживает Runtime;
- `Interactive overlay released background hold; suspending RemoteCall/carrier` — штатное снятие из JS;
- `RemoteCall suspended for background` — RemoteCall/carrier действительно освобождены;
- `Tweak stopped` и `hold cleanup`/ваш cleanup-лог — выключение прошло.

В `failure-state.json` во время удержания ожидаемы `state=running`, `operation=background-hold`, `runtimeActive=true`. После штатного снятия — `state=suspended`; считать `runtimeActive=true` ошибкой не нужно: журнал хранит факт наличия Runtime до приостановки.

## A.Live-проверка build 47

Проверено на iPhone 14 Pro (iOS 27.2.1), без публикации IPA:

- временный тестовый пакет с `background: "hold"` создал окно и двигал квадрат JS-таймером;
- после ухода в фон в логе шли `hold tick` с меняющимися координатами, а `failure-state.json` показывал `operation=background-hold`;
- возврат в приложение не пересоздал движок, таймеры продолжили идти;
- выключение пакета в UI выполнило `on_cleanup`, `Tweak stopped`, после следующего фона — `RemoteCall suspended for background`;
- отдельный тест закрыл оверлей и вызвал `backgroundHold(false)` в фоне: в логе появились `Interactive overlay released background hold; suspending RemoteCall/carrier` и `RemoteCall suspended for background`, состояние стало `suspended`.

Тестовые пакеты имели ID `com.sileolite.mvp.holdtest` и `com.sileolite.mvp.holdrelease`; в публичный репозиторий они не входят. Проверка новых `panic-full` после теста: новых файлов нет, последний — 15:05. См. [`TESTING.md`](TESTING.md).

## A.Ограничения

- Это **не** SpringBoard-инъекция: JS и RemoteCall остаются в процессе Sileo-lite. Если пользователь принудительно завершит Sileo-lite, оверлей перестанет двигаться и `on_cleanup` может не выполниться; на следующем запуске сработает failure guard/Safe Mode.
- Беззвучная аудиосессия может быть остановлена системой; при отказе `acquire` hold не считается активным и приложение использует обычный teardown.
- `background: "hold"` не даёт доступа к отсутствующим Jinsb-методам `sbh_*` и не заменяет нативные хуки. Для полной совместимости нужен отдельный SpringBoard/SPTM-загрузчик.
- `hold` не следует включать для пакетов, которым достаточно `persist`. Это режим для интерактивных оверлеев.
- Если приложение убито из app switcher, JS-cleanup с окнами не гарантируется; native-окна могут оставаться до respring. Для стабильности выключайте оверлей штатной кнопкой.

## A.Чек-лист для автора оверлея

- [ ] Manifest содержит `"background": "hold"`, `activation: persistent`.
- [ ] Есть `on_cleanup`, снимающий окна/жесты/таймеры.
- [ ] Кнопка закрытия вызывает `backgroundHold(false)` после закрытия окна.
- [ ] На переднем плане проверены открытие, drag, закрытие и повторное открытие.
- [ ] В фоне проверено, что таймеры продолжают идти, а после закрытия в Logs есть `RemoteCall suspended for background`.
- [ ] Выключение пакета снимает эффект и не оставляет окно.
- [ ] После теста нет новых `panic-full-*.ips`, устройство остаётся booted.
