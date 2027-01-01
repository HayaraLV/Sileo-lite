# Архитектура Sileo-lite

**Поддержка:** все устройства на **iOS 27.0–27.2.1**. Протестировано на **iPhone 16 Pro и iPhone 14 Pro (оба на iOS 27.2.1)**.

```
Оригинальный UIKit-UI Sileo (Sileo-lite/SileoUIKit/UI)
      │  адаптеры SileoCompat + Combine-наблюдатели
AppModel (@MainActor) ── AppLog (JSONL + in-memory)
      │
      ├─ RepositoryManager (actor) ─ URLSession ─ Packages / signed index.json
      │        └─ DebianIndexParser, CryptoKit Ed25519, pin дайджеста
      ├─ PackageManager (actor)
      │        ├─ PackageVerifier: SHA-256, ar/tar, manifest, совместимость
      │        ├─ LocalDebPackage: synthetic PackageRecord из локального .deb
      │        ├─ SecurityAnalyzer: Esprima AST
      │        ├─ TweakSandbox: JSContext + mock API + лимит шагов
      │        └─ journal/staging/backup → атомарный commit, rollback
      ├─ TweakRuntimeManager ─ JSTweakEngine (lara) → RemoteCall → SpringBoard
      │        ├─ activation persistent/action + on_cleanup
      │        └─ SileoLiteVisualTweaks ─ Larp native C → SpringBoard visuals
      ├─ NativePluginHost ─ dlopen in-process ABI 1 → plugin start/stop
      ├─ KernelRWBridge ─ ds_run / ds_* (libkrw lara-f2), RemoteProfileUpdater
      ├─ RemoteCallBridge ─ RemoteCall + сериализованная очередь
      ├─ RespringManager ─ WebKit payload из lara (только явное согласие)
      ├─ SileoLiteLibrary ─ URLSession/встроенный source → GitHub Pages + repo
      └─ DiagnosticsCenter ─ реальные состояния подсистем
```

## Интеграция lara

Ядро системных механизмов взято из `Sileo-lite/Engine/lara`: каталог `kexploit` (включая `TaskRop`, `pe`, libkrw и ANE-шаблоны) компилируется в устройство-цель; Swift-мост `RemoteProfileUpdater`, JS-мост `JSTweakEngine` и `JSTweakParams`, а также `respring.swift` переиспользуются. `EngineSupport/EngineSupport.swift` предоставляет минимальный `laramgr`-владелец сессии, который нужен неизменённому `JSTweakEngine`, и вызывает реальные C-функции; в нём нет подделывания успешных состояний.

- `KernelRWBridge` не выставляет Ready до `ds_run() == 0 && ds_is_ready()`.
- `RemoteCallBridge` не выставляет Connected без реального `RemoteCall(process:)` и последующего `getpid`.
- Ошибки, отсутствие signed profile, неподходящий билд или сеть отражаются как ошибочные/недоступные состояния.

Визуальное ядро перенесено из `Sources/Larp-iOS-main`: `NativeTweaks.m`, `Gravity.h`/`GravityMotion.h`, `HomeSnow.h`, `IconShapes.h`, helper-файлы `SnowAppearance.m`, `IconShapeArtwork.m`, `ClockArtwork.m`, `ClockLayout.m`, а также `TweakLoader.m` с upstream `tweaks/`. Используются `RemoteCall`, `RemoteArbCall` и `CHRemote`. `SileoLiteVisualTweaks.swift` привязывает native-функции к текущему `sbProc`, сериализует их через `cyRemoteLock` и вызывает из JS bridge `sileo_gravity_*`, `sileo_snow_*`, `sileo_icon_shapes_*`, `sileo_icon_orbit_*`, `sileo_anitime_*`, `sileo_status_clock_*`, `sileo_statusbar_colors_*` и `sileo_island_glow_*`. Демо Icon Bounce/Cylinder удалены из публичного набора, их native-код остаётся только в upstream дереве. Новый Gravity не зависит от JS-таймеров: CoreMotion и `NSTimer` с NSInvocation-цепочкой живут в SpringBoard; положение иконок следует за гравитацией на 20 Гц, а shake-импульс от 0.5 g направлен вверх, чтобы эффект был виден после оседания иконок. `SileoLiteVisualTweaks` хранит pending cleanup для Orbit, Gravity, AniTime, Snow, Icon Shapes, Status Clock, Status Bar Colors и Island Glow: `TweakRuntimeManager.stop` переподключает RemoteCall несколькими попытками, а `AppModel.connectRemote` повторяет отложенную очистку после восстановления сессии и принудительно снимает stale-эффект, если пакет выключен. Собственный `SileoLiteOrbit.h` добавляет Sileo Orbit: загружает PNG `AppIcon60x60` или нормализованный пользовательский PNG, переносит его в SpringBoard, создаёт неинтерактивный `UIWindow` с `UIViewController`/`UIImageView` и две `CABasicAnimation` для `position.x`/`position.y`. Состояние хранится как associated object на SpringBoard `UIApplication`; cleanup скрывает окно, отпускает root controller и удаляет ассоциацию. Это оригинальная реализация Sileo-lite, вдохновлённая overlay-подходом demo Terminus.

AniTime использует Larp `AnimeClock.h` с оригинальным GIF-набором FlexClock, который включается в target как folder reference `FlexClock/` (22 GIF и notice). Native-код ищет `SBCoverSheetWindow`/`CSProminentDisplayView`, создаёт overlay с цифрами и обновляет его `NSTimer` в SpringBoard; cleanup снимает overlay, таймер и восстановление слоя. Пакет `com.hayaralv.demo.anitime` публикует это через `sileo_anitime_apply/stop`; состояние времени системы не изменяется. Пользовательские GIF не поддерживаются.

MilkyWay (`CHMilkyWay.m`) — RemoteCall-only перенос оконного режима: заголовок и `UIWindow` создаются в SpringBoard, live app scenes размещаются через `stagestrip_milkyway_open` (импортированный из Houdini27 сценовый хостинг), а заголовок получает `UIPanGestureRecognizer` с no-op `NSInvocation`. `SileoLiteVisualTweaks` держит `DispatchSourceTimer`, который под `cyRemoteLock` опрашивает состояние и translation жеста и двигает окно через `setCenter:`. В SpringBoard не загружается пользовательский dylib и не ставятся hooks; SPTM/code-signing bypass не используются. Пока сессия окон активна, `AppModel.handleAppDidEnterBackground` пропускает обычный `remote.suspendForBackground`, а `AudioKeepAlive` (UIBackgroundModes=audio, беззвучный WAV) не даёт процессу уснуть. Это исключение нужно для drag-polling и повышает риск background-сессии; см. [`MILKYWAY.md`](MILKYWAY.md). С build 47 тот же именованный audio-hold доступен JS-оверлеям через manifest `background: "hold"`; владелец `tweak:<packageID>` снимается при выключении пакета или `backgroundHold(false)`, MilkyWay использует отдельный owner `milkyway`. Общий контракт и live-проверка — [`BACKGROUND_OVERLAYS.md`](BACKGROUND_OVERLAYS.md).

Snow исправлен на падение сверху вниз: `SnowAppearance.m` выставляет `emissionLongitude = π` вместо бокового `π/2`; `LarpSnowEmitterGeometry` по-прежнему может включить spawn по всей высоте. Icon Shapes 1.1.0 расширяет `IconShapeArtwork` квадратной маской и принимает custom PNG через `lara_icon_shapes_mask`/`ish_custom_mask`; alpha-канал PNG используется как CALayer mask. Status Clock, Status Bar Colors и Island Glow подключают native-функции Larp (`lara_status_clock`, `status_bar_apply_colors`, `dynamic_island_apply_native`) через отдельные Swift-обёртки с pending/force-stop cleanup.

Sileo Orbit 1.1.0 принимает `customPNG` из нового `image`-поля config. `SileoImageStorage` проверяет PNG, уменьшает его и вписывает в прозрачный квадрат 512×512 в `Application Support/SileoLite/images/`, после чего config хранит только относительный путь. Native-функция `lara_sileo_orbit_image` передаёт эти байты в SpringBoard; кадр `UIImageView` всегда имеет размер из параметра `size` (40–110 pt), поэтому разрешение исходника и его соотношение сторон не влияют на отображаемый размер.

### Lifecycle

`laramgr` хранит generation, cleanup queue и флаги teardown/background. `AppModel.handleAppDidEnterBackground()` останавливает persistent-твики, кроме визуалов с `background: persist` и `.hold`-пакетов с живым owner; для остановленных запускается `on_cleanup`. Если активен хотя бы один `.hold`-владелец или MilkyWay, RemoteCall не уничтожается и `ds_suspend_carrier()` не вызывается: их беззвучный audio hold и drag-polling требуют живого RemoteCall. Иначе RemoteCall уничтожается и carrier приостанавливается. Снятие `.hold` из фона (`backgroundHold(false)` или отказ аудио) проходит через `Interactive overlay released background hold; suspending RemoteCall/carrier`: сначала teardown, затем освобождение аудиосессии. При foreground `handleAppDidBecomeActive()` вызывает `ds_resume_carrier()`, пересоздаёт RemoteCall только если он был подключён, и восстанавливает отсутствующие enabled persistent-твики; `ds_run()` не повторяется. `RemoteCallBridge` дополнительно имеет `backgroundSuspendInFlight`/`connectionAttemptInFlight`: `suspendForBackground()` сразу выставляет `backgroundCyclePending`, ждёт до 10 секунд уже идущую инициализацию и отклоняет новый `connect()` на время background-цикла; `resumeAfterBackgroundIfNeeded()` дожидается завершения suspend. Это устраняет гонку, дававшую `Session initialization failed` и не дававшую cleanup Gravity/AniTime дойти до SpringBoard. `teardownForLifecycle()` (respring/background во время init) делает `RemoteCall.destroy → ds_fini`; для respring/terminate native-визуалы снимаются, для background — нет (кроме MilkyWay/JS hold). `applicationWillTerminate` вызывает синхронный `terminateForLifecycle()`. Это закрывает утечку synthetic SpringBoard worker/socket carrier, не ломая видимость native-эффектов на Home Screen.

`JSTweakEngine.stop` инвентаризует `on_cleanup` callbacks, разрешает bridge-вызовы только на время cleanup и затем освобождает JSContext. Для one-shot действия `TweakRuntimeManager.runOnce` создаёт engine, выполняет скрипт и сразу его останавливает, не меняя `enabled`.

## Пакетный формат Sileo-lite

`.deb` — стандартный ar-контейнер с `debian-binary`, `control.tar*`, `data.tar*`; tar-записи проверяются до записи на диск. Ссылки, устройства, абсолютные пути, `..`, дубликаты и чрезмерные размеры отклоняются. В `data.tar` обязателен `SileoLite/manifest.json` schema 1; для JS — UTF-8 entry point `.js` не более 2 MiB. Контрольные и data-архивы могут быть plain/gzip/bzip2; xz/zstd не поддерживаются.

Manifest задаёт id/version/name/runtime/entryPoint/config/permissions/minIOS. Version и id сверяются с индексом, `control` — с индексом. `resource` и `configuration` устанавливаются как app-local данные и не меняют системные процессы. `springboard-extension` и `unknown` блокируются. `native-library` разрешён только как schema 2 `type: native_plugin`, `activation: persistent`, с `plugin: {abi: 1, mode: in-process}` и ровно одним `.dylib` в `SileoLite/`; `files` SHA-256 обязателен. Обычный `.deb` без manifest не может быть native plugin.

`NativePluginHost` проверяет thin arm64/arm64e Mach-O, `MH_DYLIB` и `LC_ID_DYLIB`, затем вызывает `dlopen(RTLD_NOW | RTLD_LOCAL)` по явному действию пользователя. Хост не инжектит код в SpringBoard, не патчит ядро и не обходит code signing/SPTM. Плагин получает версионируемый C ABI [`SileoLitePlugin.h`](../Sileo-lite/Bridge/SileoLitePlugin.h): `start`/`stop`, лог и чтение config. `stop` вызывается при выключении; `dlclose` не выполняется, поэтому обновлённый `.dylib` в том же процессе требует перезапуска приложения. Native plugin не требует Kernel R/W/RemoteCall, после установки/обновления выключен, а включённый восстанавливается при следующем запуске под контролем `RuntimeFailureGuard`. Подробности и границы — в [`NATIVE_PLUGINS.md`](NATIVE_PLUGINS.md).

Установка идёт в staging внутри `transactions/<uuid>/new`; исходные версии переносятся в `backup`, затем новая версия — в `installed/<package>`, журнал помечается committed, обновляется `installed.json` и история. При сбое до committed выполняется rollback; при следующем старте `PackageManager` завершает/откатывает транзакцию по `transaction.json`.

### Локальный `.deb`

`LocalDebPackage` разбирает `ar`, `control.tar*` и `data.tar*`, читает `control` и `SileoLite/manifest.json`, строит `PackageRecord` с синтетическим источником `local://SileoLite/Imports` и фактическими SHA-256/размером. Зависимости, конфликты, Provides и Replaces берутся из `control`; `Depends`/`Pre-Depends` поддерживаются. Для root-пакета `PackageManager.inspectLocalDeb` использует тот же `inspectDownloaded`, что и для репозиториев. В `execute` байты локального пакета передаются через `localArtifacts`, поэтому скачивания по URL не происходит; зависимости при этом разрешаются и скачиваются обычным путём из установленных пакетов или кэша/репозиториев.

Локальная установка — отдельный путь с явным подтверждением: `confirmedLocalImport` требуется даже для Unknown, а для Suspicious дополнительно нужен `allowLocalSuspiciousOverride`. Blocked отклоняется всегда. Активная очередь больше не блокирует локальный импорт; после успеха `AppModel` обновляет installed/history/runtime, сохраняет конфигурацию заменяемой версии и удаляет только queue-действия для изменившихся пакетов. UI: `SileoLocalImportViewController` (список `.deb` в Documents), `SileoLocalPackageReviewController` (отчёт и confirm), `UIDocumentPicker` и приём файла через `application(_:open:)`. Files sharing и UTI объявлены в явном `Sileo-lite/Info.plist`.

## Доверие

1. Ed25519-подпись индекса проверена закреплённым public key → базовый уровень Verified.
2. HTTPS + совпавший сохранённый SHA-256 индекса → Trusted (без криптографической подписи).
3. Неподписанный localhost/новый неподтверждённый источник или неполный анализ → Unknown.
4. High findings → Suspicious; critical или провал проверки → Blocked.
5. Локальный `.deb` — всегда Unknown: его SHA-256 доказывает целостность файла, но не личность разработчика.
6. Native plugin получает high-finding `native.unreviewed`: проверяются Mach-O, hashes и ABI, но не поведение нативного кода. Это Suspicious, не Verified-анализ.

Подпись не «повышает» пакет после статического анализа: итоговый уровень — минимум из проверки и анализа. Unknown/Suspicious требуют явного override; Blocked нельзя установить. Это оценка риска, не гарантия безопасности.

## Песочница и JS

Парсер Esprima 4.0.1 (vendored, лицензия рядом) строит настоящее AST; анализ идёт по вызовам, селекторам, циклам, таймерам, try/throw и динамическим вызовам. Runtime Simulation выполняет инструментированный скрипт в отдельном JSContext с mock-реализациями `log`, `r_pref_*`, `r_class/sel/responds/nsstr`, `r_msg2`, таймерами, `on_cleanup`, всеми `sileo_*_apply/stop` bridge-функциями и запрещённым `dz_zero_system_file_page`. Доступа к реальному RemoteCall, libkrw, VFS или файлам в этом контексте нет; visual mock только подтверждает контракт вызова. Лимит шагов ограничивает циклы/рекурсию; жёсткой ОС-изоляции памяти и отдельного процесса нет — это явно показывается в UI.

## Интерфейс

Активное приложение стартует с `SileoLiteAppDelegate` и оригинального `Main.storyboard`: Featured, Sources, Packages, Search, Package Details, Downloads/попап, Settings. News-вкладка удалена; Runtime-вкладки тоже нет. В меню по аватару на Featured внизу добавлена секция **Runtime** (`SettingsViewController`): только проверка/запуск Kernel R/W и RemoteCall без повторного `ds_run`. Управление твиками находится в карточке пакета во вкладке **Packages** (`PackageViewController`): switch включения/выключения, **Run** для action-твиков и **Change** для конфигурации. System Console, Logs и Security & Install Policy остаются в Settings. Все контроллеры и XIB взяты из `SileoUIKit/UI`; оригинальный backend не компилируется. `SileoCompat` подменяет модели и менеджеры Sileo на `AppModel`, `PackageManager`, `RepositoryManager`, `TweakRuntimeManager`, `KernelRWBridge` и `RemoteCallBridge`. Встроенные Install/Update/Delete/Update All вызывают `applyBuiltInQueueActions` напрямую, чтобы не зависеть от Downloads-popup; ручные queue-действия остаются. В `AppModel` при старте гарантируется встроенный источник **Sileo-lite Library** (`site/repo/`), дубликаты источника схлопываются; он помечен `isSystem` и не удаляется. Вкладка Packages и категории репозитория показывают каталог и установленные пакеты из одной модели. Bootstrap отбрасывает queue-действия для отсутствующих пакетов и удаляет известные retired packages (`openapp`, `opensafari`, `fixtures.*`, `iconbounce`, `cylinder`). Для встроенной библиотеки и inline-script JSON-источников (`packages[].script`) смена unsigned digest пере-пинит индекс; остальные пользовательские источники сохраняют предупреждение `indexChangedSincePin`. Cleanup Orbit переподключает RemoteCall, а при неудаче держит pending cleanup до следующего соединения; при connect с выключенным Orbit вызывает force-stop. `Repo.reloadInstalled` читает installed напрямую из AppModel, чтобы не рекурсировать через `RepoManager.repoList`. Suspend carrier идемпотентен; `willResignActive` запускает его заранее для app-switcher force-quit.

При холодном запуске (вне XCTest и если не открыт `.deb`) показывается `SileoLiteWelcomeViewController`: он асинхронно загружает `welcome.json` и `library.json` с зашитого в приложение HTTPS-хоста `hayaralv.github.io/Sileo-lite/`, показывает greeting и первые пять пакетов. Remote URL не может перенаправить приложение на другой хост; устанавливать пакеты с этого экрана нельзя. Без сети используется локальный fallback. Welcome не запускает kernel и не блокирует его.

Пакетная карточка `PackageViewController` получает кнопку **Change**, если установленный пакет имеет непустой `config`; из неё открывается общий `SileoConfigViewController`. Цветовые поля используют системный `UIColorWell`. Строка `image`-поля кликабельна: пустое значение открывает `UIDocumentPickerViewController` для PNG, заполненное — action sheet с заменой/сбросом (с popover source для iPad); прежняя неработавшая accessory-кнопка удалена. Остальные типы — существующие toggles/sliders/text/pickers. `SileoImageStorage` нормализует выбранный PNG в 512×512; `AppPaths.writeProtected` хранит его в app-контейнере. Это работает для любых будущих твиков, а не только для демо и Orbit/Icon Shapes.

В Settings добавлен раздел `Sileo-lite`: Import Local .deb…, System Console (реальные состояния Kernel R/W, RemoteCall, подписанного профиля, диагностика и respring), Logs, Security & Install Policy, Package Queue. В карточке установленного JS-твика во вкладке Packages — switch включения/выключения (с предложением запустить Runtime, если он ещё не готов) или **Run**, а также **Change** для `config`. Native plugin получает такой же switch/Change в карточке и в `SileoLitePackageOptionsController`, но без требования RemoteCall. Кнопки **All On/All Off** учитывают и JavaScript, и native plugins; JS-часть по-прежнему требует RemoteCall. В пакетном меню — Security & Sandbox, Change Configuration для установленных пакетов с config и Options (конфигурация, отчёт проверки). `SileoTeamViewController` больше не обращается к `sileo-team.json`: он показывает встроенный `SileoCredits` и полный текст acknowledgements через оригинальный `LicenseViewController`. Видимые надписи Sileo заменены на Sileo-lite; внутренние имена классов оставлены для совместимости. Прежний SwiftUI-интерфейс лежит в `LegacyUI_SwiftUI` и в цель не входит.

## Ultimate и Developer Studio

`UltimateAccess` хранит публичный Ed25519-ключ и проверяет токен `SLU1.<payload>.<signature>`: подпись, срок и совпадение `device` с salted installation code. Приватный signing key и CLI выдачи находятся вне приложения/публичного репозитория. Capabilities (`build-override`, `developer-studio`, зарезервированные `advanced-injection`, `premium-library`) входят в подписанный payload. Старый публичный allowlist удалён.

Developer Studio — UIKit-экран из `SileoCompat/SileoLiteExtras.swift`, доступный при capability `developer-studio` после включения Developer Mode. Проекты лежат в `Application Support/SileoLite/developer-projects`; пути файлов проверяются на traversal. `InlineDebBuilder.build(manifest:payload:)` пишет настоящий `.deb` из manifest и всех файлов проекта, а `DebArchive.read` в DEBUG-проверке подтверждает структуру. Это только редактор/сборка: live-preview, автоматическая установка и серверные функции оставлены следующими этапами.
