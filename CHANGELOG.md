# Sileo-lite 2.0.0 RRC — device-only

Дата подготовки: 2027-01-01. Сборка: **2.0.0 RRC (48)**, только устройство владельца. Публичный релиз, загрузка IPA и тег не выполнялись.

## RRC (build 48)

- **Build-диапазоны вместо жёсткого списка.** `supportedBuilds` теперь принимает `>=`, `<=`, `>`, `<`, `=`, точные номера, условия через запятую (AND внутри записи) и несколько записей (OR). Например, `">=46"` разрешает build 46, 47, 48 и выше; `">=45,<48"` — диапазон; `">=45"` заменяет перечисления. Все 45 портов и три новых визуала библиотеки переведены на `">=45"`.
- **JITGlassUI 2.1.0/2.2.2-совместимость.** Проверен данный тестером `.deb`: скрипт устанавливается штатным локальным импортом, получает доступ к low-level `r_class`/`r_sel`/`r_responds`/`r_msg2`/`r_nsstr` и доходит до READY. Настоящая инъекция dylib/SPTM и Jinsb assembly-runtime в RRC не входят; это RemoteCall/JS-совместимость.
- **Ultimate licensing v2.** Публичный UUID-allowlist и показ UUID/токена удалены. Лицензия — подписанный Ed25519-токен `SLU1...`, привязанный к salted installation code; поддерживаются планы `owner`/`pro` и capabilities `build-override`, `developer-studio`, зарезервированные `advanced-injection` и `premium-library`. Приватный ключ хранится вне репозитория; добавлен CLI `Tools/issue_ultimate_license.swift`. Owner-лицензия встроена и привязана к текущему installation code.
- **Developer Studio (Ultimate Pro).** Новый экран в Settings → Sileo-lite (при включённом Developer Mode): локальные проекты, просмотр дерева файлов, создание файлов, UTF-8 редактор, проверка JSON `manifest.json` и сборка настоящего `.deb` с Share sheet. Установка/запуск собранного пакета идут обычным локальным импортом; live-preview и облачные функции пока не реализованы.
- **Публичный GitHub очищен.** `main` переписан в documentation-only (README, CHANGELOG, Docs, featured/assets), удалены исходники, тесты, бэкап, IPA/`.deb` и ветка `backup/build16-before-tabbar-fix`; публичный `site/ultimate-access.json` удалён вместе с allowlist. `gh-pages` (`cac6fc3`) остаётся базовым репозиторием 56 пакетов с range-гейтом; источник и signing key — в приватном контуре.
- **Проверка RRC:** `build-for-testing`, подписанная Debug- и Release-сборка 48 проходят. Live на iPhone 14 Pro: приложение запустилось как `2.0.0 RRC (48)`, owner-лицензия дала `Ultimate Owner` и все четыре capability, Developer Studio собрал `.deb` (`RRC Studio Test 1.0.0`, 6336 bytes, 3 data entries), после фона подтверждён `RemoteCall suspended for background`. Новых panic нет. Ручной Share sheet и ручной ввод лицензии в UI не автоматизированы (DEBUG-путь проверки — см. `TESTING.md`).

## RC3 (build 47) — интерактивные оверлеи в фоне

- **Новый режим `"background": "hold"` для JS.** Интерактивный оверлей может продолжать опрос SpringBoard и двигаться в фоне: процесс Sileo-lite и RemoteCall удерживаются беззвучным audio keep-alive. `background: "restore"` и `"persist"` сохраняют прежнюю семантику.
- **Безопасное снятие hold.** `backgroundHold(false)` из JS — закрытие оверлея — сначала отцепляет RemoteCall/carrier и только затем останавливает аудиосессию. Штатное выключение пакета вызывает `on_cleanup`, снимает owner и при следующем фоне включает обычный teardown. Если аудиосессия не запустилась, приложение не удерживает фон и не оставляет RemoteCall активным против политики lifecycle.
- **Единый владелец аудиосессии.** `AudioKeepAlive` переведён с числового счётчика на набор именованных владельцев. MilkyWay использует `milkyway`, JS-пакет — `tweak:<packageID>`. Повторный вызов идемпотентен; освобождение одного из нескольких оверлеев не снимает общий hold.
- **Независимость от посторонних твиков.** При фоне сохраняются только `persist`-эффекты и `hold`-пакеты с живым owner; остальные движки штатно останавливаются. При возврате в приложение существующий RemoteCall продолжает работать без повторного `ds_run()`.
- **Быстрый возврат в фон.** Если пользователь успел снова уйти на Home Screen, пока после foreground возобновлялся carrier, Sileo-lite больше не начинает новый `RemoteCall init`: приложение повторно приостанавливает carrier и записывает `suspended`. Это убирает лишние `RemoteCall init failed` из лога быстрого переключения.
- **Live-проверка build 47 на iPhone 14 Pro (iOS 27.2.1).** Временный тестовый пакет с `background: "hold"` двигал окно JS-таймером после ухода в фон; `failure-state.json` показывал `operation=background-hold`. Возврат в Sileo-lite не пересоздал движок. Выключение пакета выполнило cleanup и затем `RemoteCall suspended for background`. Отдельный тест закрыл оверлей и вызвал `backgroundHold(false)` в фоне: подтверждены `Interactive overlay released background hold; suspending RemoteCall/carrier` и `RemoteCall suspended for background`. Тестовые пакеты в публичный репозиторий не входят.
- **Компиляция:** `build-for-testing` и подписанная Debug-сборка 47 прошли. Новые unit-тесты проверяют декодирование `background: "hold"` и то, что JS-хук `backgroundHold` недоступен без явного разрешения manifest.

## RC2 (build 46) — исправления

- **Локальный импорт всегда выключен.** Свежий импорт уже ставился `enabled=false`, но повторный импорт уже включённого JS-пакета наследовал старое `enabled=true`; теперь локальный `.deb`/`.js` всегда ставится с `enabled=false`. Обновления из репозитория по-прежнему сохраняют `enabled`.
- **Импорт больше не трогает посторонние твики.** Транзакция получает точный список затронутых package ID (установка, зависимости, конфликтующие удаления) и останавливает только их. Раньше `apply` делал `stopAll` и затем re-restore всех запущенных твиков, что могло давать ложный respring при локальном импорте.
- **Выключение без живого RemoteCall.** `All Off` теперь останавливает и JS-движки, а не только native plugins, и не пытается переподключать RemoteCall для каждого пакета; очистка, требующая моста, остаётся отложенной. Локальное выключение больше не блокируется отсутствием RemoteCall на уровне модели.
- **Picker-поля конфигурации.** Кнопка выбора получила явный frame/accessibility; раньше как accessoryView она могла быть нулевого размера, из-за чего меню формы Icon Shapes не открывалось.
- **Build-гейт 45/46.** Все 45 портов и три новых визуала (SpringBoard Layout, Floating Dock, MilkyWay) разрешены на build 45 и 46; документация и публичный `gh-pages` обновлены.
- **Компиляция:** `build-for-testing` и unsigned Release build 46 прошли. Live-проверка RC2 не выполнялась: телефон не был подключён.

## Добавлено

- **Ultimate Access (историческая схема RC2/RC3, заменена в RRC).** Скрытый allowlist по UUID устройства: в публичном `site/ultimate-access.json` и локальном кэше хранились SHA-256-токены; сырой UUID не отправлялся. Владелец управлял токенами в JSON. В RRC публичный allowlist и показ UUID/токена удалены и заменены подписанными device-bound лицензиями.
- **Build-гейт** — `supportedBuilds` / `supported_builds` в manifest. `PackageVerifier` блокирует установку на несовместимой сборке, `TweakRuntimeManager.start`/`runOnce` повторяют проверку при запуске. Все 45 портированных пакетов и три новых визуала (SpringBoard Layout, Floating Dock, MilkyWay Windows) требуют build 45, 46 или 47.
- **Live Sandbox** — изолированный 45-секундный запуск одного persistent-твика с автоотключением. Сравниваются boot time и PID SpringBoard, проверяется health RemoteCall и фактическое состояние tweak. После запуска сохраняются результаты `passed`, `failed`, `respring`, `panic`, `interrupted`; уход приложения в фон прерывает trial. Песочница не предотвращает kernel panic — она делает сбой атрибутируемым через существующий failure journal/Safe Mode.
- **45 портированных Jinsb/Cyanide-твиков** из 8 указанных источников — 57 записей сведены по ID в 45 уникальных пакетов, включая LumiRepo, Nexium, Mtech Source, SpringBoard Accents, Jinsb, Lober26, Ginsu/Cyanide и Island Source. Для всех собраны стандартные `.deb` с `SileoLite/manifest.json`, control-метаданными, `config` и build-гейтом. Базовый репозиторий содержит **56 пакетов** (11 встроенных визуалов + 45 портов).
- **Импортёр `Tools/import_external_tweaks.py`** — загрузка и нормализация восьми форматов источников, проверка опубликованных SHA-256, дедупликация с приоритетом официальных Jinsb/Lober26, перенос `prefs` (`switch`, `slider`, `number`, `integer`, `text`, `color`, `choice`, `note`) и `@param` в manifest, запись provenance в `DemoTweaks/Sources/Ports/port-index.json`.
- **Публикация портов в базовый репозиторий** — `Tools/build_library_site.py` собирает портированные исходники вместе со встроенными визуалами, пересобирает `site/repo/Packages`, `site/repo/debs`, `site/library.json` и список на странице репозитория; итог опубликован в `gh-pages` (56 пакетов).
- **Документация разработчика** — `Docs/SANDBOX.md`, `Docs/ULTIMATE_ACCESS.md`, `Docs/PORTED_TWEAKS.md`; обновлены `Docs/TWEAK_AUTHORING.md`, `Docs/TESTING.md`, `Docs/CREDITS.md`, `README.md`.
- **Перетаскивание объекта на SpringBoard** — документированный RemoteCall-only пример на базе MilkyWay: настоящие `UIWindow` SpringBoard с app scene, перетаскивание за заголовок и кнопка закрытия без инъекции dylib/SPTM. Статус — экспериментальный, см. ограничения.
- **In-process host сторонних `.dylib`** — загрузка одного schema 2 native-plugin `.dylib` внутри процесса Sileo-lite, версионируемый C ABI, обязательные `start`/`stop`, app-local config, проверка контракта и отказ от SpringBoard/SPTM-инъекции.

## Изменено

- Переключатели пакетов в основной карточке, Sileo-lite Options и хабе теперь показывают фактическое состояние `TweakRuntimeManager` (запущен ли движок), а не только сохранённый флаг `enabled`.
- Импорт Jinsb/Cyanide-источников по-прежнему упаковывает скрипт в настоящий `.deb` до проверки и установки; установленные артефакты остаются только `.deb`.
- Сборка 2.0.0 переведена на `MARKETING_VERSION 2.0.0`, `CURRENT_PROJECT_VERSION 45`.
- Базовый репозиторий и сайт обновлены до 56 пакетов; новые три визуала и 45 портов помечены `supportedBuilds: ["45", "46", "47"]`. Публичный v1.3.0 это поле не проверяет, поэтому новые пакеты не предназначены для установки на старую сборку.

## Исправлено

- Два портированных скрипта получили семантически эквивалентные синтаксические правки для Esprima 4: `local.lineageqs` (object spread заменён на `Object.assign`) и `springboardaccents.badgetint` (optional catch binding заменён на `catch (error)`). Исходные SHA-256 сохранены в provenance; все 45 скриптов теперь проходят синтаксический разбор.
- Уход Sileo-lite в фон во время Live Sandbox больше не даёт ложный `passed`: trial прерывается, пакет выключается.
- Опечатка в подтверждении Live Sandbox (`Resping` → `Respring`) и явное требование не уводить приложение в фон.
- Ultimate Access token теперь вычисляется с солью конкретной сборки; соль и формула не публикуются в документации, а сырой UUID сам по себе не позволяет вычислить токен. В тестовых данных и текущих docs UDID устройства заменён на placeholder.

## Проверка

- `build-for-testing` для build 45, 46 и 47 с `generic/platform=iOS`: **успешно**; unsigned Release build 46 собран и упакован в IPA. Для build 47 собрана подписанная Debug-сборка для iPhone и проведена live-проверка нового background hold.
- Добавлены unit-тесты `BuildGateTests`, `UltimateAccessTests`, `TrialSandboxTests`; тесты компилируются в составе test target.
- Все 45 портированных скриптов разобраны Esprima 4 с той же нормализацией `??`/`?.`, что использует `SecurityAnalyzer`; ошибок разбора нет.
- Все 45 пакетов собраны в `.deb`; сгенерированный базовый репозиторий проверен на наличие 56 `.deb`, соответствующих записей в `Packages` и `library.json`.
- **Live-проверка 45 портов и MilkyWay не выполнялась.** Телефон был заблокирован/Safe Mode; после инцидента panic 80 установки поверх активного RemoteCall запрещены. Совместимость портированных твиков и MilkyWay на живом SpringBoard не подтверждена.
- **Build 45 (2.0.0) live:** подписанный Debug установлен на iPhone 14 Pro после безопасного teardown; устройство запустило 2.0.0 (45), Runtime auto-start и Ultimate Access allowlist refresh прошли, background teardown подтвердил `RemoteCall suspended for background`. Panic-счётчик остался 80. Live Sandbox, 45 портированных пакетов и MilkyWay не запускались.
- **Build 46 (RC2) live:** не проверялся — телефон не подключён. Проверены только компиляция и сборка IPA; установка/запуск требуют следующего безопасного цикла.
- **Build 47 (RC3) live:** подписанный Debug установлен после `state=suspended`, `runtimeActive=false` и при отсутствии процесса Sileo-lite. На iPhone 14 Pro проверены auto-start Runtime, локальный импорт выключенным, фоновое движение JS-оверлея (`background: "hold"`), возврат в приложение, `on_cleanup` при выключении и снятие hold через `backgroundHold(false)` в фоне. После каждого сценария подтверждён `RemoteCall suspended for background`; новых `panic-full` нет, последний файл — 15:05. 45 портов, MilkyWay, Floating Dock, SBLayout и полный набор кнопок UI в этом прогоне не проверялись.
- **Публичный репозиторий:** `gh-pages` → `fd8eb2d` (RC3); 56 пакетов, `supportedBuilds` у 45 портов и трёх новых визуалов — `["45", "46", "47"]`. IPA, тег и релиз не публиковались.

## Известные ограничения

- Портированные Jinsb-скрипты — это прежде всего порты упаковки и метаданных. `hook` в Sileo-lite остаётся polling-адаптером, `always`/`filter` — совместимыми заглушками. 31 из 45 пакетов использует `hook`, 5 — `always`. Скрипты, которым нужны настоящие SpringBoard-хуки или непрерывная работа в фоне, могут работать частично или не работать.
- Live Sandbox проверяет запуск и признаки respring/panic в окне наблюдения, но не доказывает визуальную корректность твика и не может предотвратить kernel panic.
- MilkyWay Window остаётся нестабильным и live-неподтверждённым; предыдущая попытка завершилась Safe Mode и panic 80 (`sbflush`). Не включать без отдельного ручного теста.
- SpringBoard/SPTM-инъекция не реализована; сторонние `.dylib` загружаются только in-process в Sileo-lite с ABI-проверкой.
- Glass Island и ещё несколько портов зависят от отсутствующих методов `sbh_applyClearGlass`/`sbh_removeGlass`/`sbh_hasGlass`; без нативного SpringBoard-слоя они не заработают. Это следующий архитектурный этап, не исправляется манифестом.
- Для реального test-прогона нужен отдельный безопасный teardown и чистое устройство; установка test runner поверх живого Runtime запрещена.
