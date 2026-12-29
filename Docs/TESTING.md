# Проверка

## На физическом устройстве

Выполнено на подключённом **iPhone 14 Pro (iPhone15,2), iOS 27.2.1 (24B156)**:

```sh
xcodebuild -project Sileo-lite.xcodeproj -scheme Sileo-lite -configuration Debug \
  -destination 'platform=iOS,id=00008120-000154C81AD0C01E' \
  -derivedDataPath /tmp/SileoLiteDeviceDerived -allowProvisioningUpdates test
```

Итог: `TEST SUCCEEDED`, **40 обычных тестов, 0 падений**; **7 opt-in live-тестов** пропускаются без `TEST_RUNNER_SILEO_LIVE_TWEAK_DEMO=1`. Сборка подписана Apple Development, установлена и запущена на устройстве.

## Матрица

| Сценарий | Где проверяется |
|---|---|
| точные/неверные SHA-256, повреждённый архив | `PackageManagerTests`, `ArchiveAndCompressionTests` |
| подмена manifest/runtime, native dylib | `ArchiveAndCompressionTests`, `PackageManagerTests` |
| path traversal, symlink, дубликаты, лимиты tar | `ArchiveAndCompressionTests` |
| plain/gzip/bzip2 decompression; отказ xz/zstd | `ArchiveAndCompressionTests`, `RepositoryTests` |
| подписанный JSON-индекс, неверный ключ, pin и смена дайджеста | `RepositoryTests` |
| HTTP/сетевая ошибка репозитория (503) | `RepositoryTests` |
| зависимости/Provides/обновление зависимостей/конфликты | `VersionAndDependencyTests`, `PackageManagerTests` |
| установка, конфигурация, update, удаление, сохранение флага enabled | `PackageManagerTests` |
| зависимости устанавливаются одной транзакцией | `PackageManagerTests` |
| postinst не выполняется | `PackageManagerTests` (маркер внутри control.tar) |
| Unknown требует override; native runtime отклоняется | `PackageManagerTests` |
| локальный `.deb`: SHA/манифест/Unknown, подтверждение, замена версии с сохранением config | `PackageManagerTests` |
| локальные зависимости из `control.Depends`; Suspicious требует отдельного override | `PackageManagerTests` |
| `.deb` без `SileoLite/manifest.json` отклоняется | `PackageManagerTests` |
| встроенные демо `DemoOpenApp`/`DemoOpenSafari`/`DemoGravity`/`DemoSnow`/`DemoIconShapes`/`DemoIconBounce`/`DemoCylinder` проходят проверку и mock-песочницу | `PackageManagerTests` |
| `on_cleanup` выполняется при stop, bridge-вызовы внутри cleanup разрешены | `JSTweakEngineTests` |
| дубли package ID в каталоге схлопываются по source+package (keep newest) | `CatalogSanitizerTests` |
| восстановление прерванной транзакции | `PackageManagerTests` |
| AST: безопасный JS, eval, бесконечный цикл, утечка таймеров, динамический селектор, VFS-ноль, неизвестные функции, ошибки синтаксиса, callback | `SecurityAnalyzerTests` |
| sandbox: mock API, лимит шагов/рекурсии, запрет VFS, симуляция таймеров | `SandboxSimulationTests` |

## Live-проверка и ограничения

- На этом iPhone вручную/opt-in live-тестом подтверждены реальные `ds_run()`/libkrw (`selftest rc=0`), RemoteCall-сессия SpringBoard и исполнение JavaScript в SpringBoard. Kernel R/W и RemoteCall не стартуют автоматически; итог зависит от signed profile, билда и состояния устройства.
- Background/foreground live-тест выполнил те же методы AppModel, что вызывает AppDelegate: persistent-твики с `background: restore` останавливаются, RemoteCall уничтожается, вызывается `ds_suspend_carrier()`. Твики с `background: persist` намеренно оставляют native-эффект в SpringBoard. Затем foreground вызвал `ds_resume_carrier()` (`rc=0`) и пересоздал RemoteCall без повторного `ds_run()`. После теста выполнен полный teardown; новых `panic-full-*.ips` не появилось.
- Gravity 2.0.0 live-тест через JavaScriptCore вызвал `sileo_gravity_apply` в режиме `tilt`; upstream-лог нового Larp core подтвердил 35 Home Screen иконок, physics behaviors и `Tilt & Shake enabled`. После короткой паузы `engine.stop` запустил `on_cleanup` → `sileo_gravity_stop`; лог подтвердил восстановление иконок до teardown. Устройство осталось подключено, новых panic-логов нет.
- Snow, Icon Shapes (13 иконок), Icon Bounce и Cylinder проверены live через JS bridge: каждая функция применила native-эффект и вернула `true`, затем `on_cleanup` снял эффект и вернул `true` до teardown. 
- Проверено, что visual-эффект с `background: persist` переживает `RemoteCallBridge.suspendForBackground()`: после suspension cleanup не выполнился, эффект остался в SpringBoard, после foreground RemoteCall пересоздался, и только явный `engine.stop` выполнил cleanup.
- Live-тест с созданием `UIAlertController` из SpringBoard через текущий JS-мост был нестабильным (SpringBoard перезапустился), поэтому alert-демо удалено. В приложении остались демо, открывающие Settings/Safari через `UIApplication.openURL:options:completionHandler:`.
- Первый live-лог включения демо показал `LSApplicationWorkspace is unavailable`, а `SBUIController` в iOS 27 отсутствует. Финальный live-тест при `SBLockScreenManager.isUILocked = 0` выполнил `UIApplication.openURL:options:completionHandler:` и реально запустил `MobileSafari.app/MobileSafari`; это подтверждено списком процессов устройства.
- Реальные сторонние репозитории с PGP, xz/zstd, maintainer scripts или native payload — такие форматы должны быть отклонены/помечены, а не объявлены совместимыми.
- Интерактивное визуальное прохождение экранов импорта, Runtime, welcome и благодарностей не проверялось: на Hackintosh iPhone Mirroring недоступен. Проверены сборка, 40 обычных unit-тестов на устройстве, установка/запуск, наличие Info.plist-ключей, открытие настоящего `.deb` через URL, лог приложения (`Loaded local .deb review`, один `Inspected local .deb`) и успешный `Transaction committed` для локальных LumenCore и AuroraAccent. Запуск MobileSafari и Gravity подтверждены отдельными live-тестами.
- Opt-in live-тесты запускаются только явным флагом `TEST_RUNNER_SILEO_LIVE_TWEAK_DEMO=1`; обычный прогон их пропускает. Сейчас их семь: доступность SpringBoard-биндингов, реальный запуск Safari через `UIApplication.openURL:options:completionHandler:`, background/foreground цикл carrier+RemoteCall, Gravity 2.0.0 apply/cleanup, Snow/Icon Shapes/Icon Bounce/Cylinder, visual при RemoteCall suspension и destructive respring teardown.
- Destructive respring-тест `testLiveRespringTearsDownBeforeShowingPayload` подтвердил реальный сценарий: после teardown (`lifecycle teardown (respring)` + `RemoteCall and kernel context torn down`) тестовый хост показал настоящий WebKit payload; SpringBoard перезапустился с PID 37 на 625, приложение после respring завершилось. `xcodebuild` при этом ожидаемо теряет runner и показывает failed — это не провал teardown. В `systemCrashLogs` число `panic-full-*` осталось 57, самый свежий файл — 04:56; новых panic после respring нет и спустя несколько минут устройство остаётся booted. Для обычного прогона тест пропускается.
- Реальный OS background + SIGKILL без respring: Debug-сборка запущена с DEBUG-only `SILEO_DEBUG_AUTOSTART_RUNTIME=1`, дождались `kernel=ready remote=connected`, затем host вывел Sileo-lite в фон через `devicectl ... process launch com.apple.mobilesafari`. В логе появились `Application entered background; suspending runtime carrier`, `lifecycle background: suspending RemoteCall/carrier` и `RemoteCall suspended for background`. После этого процесс Sileo-lite (PID 714) получил SIGKILL; приложение исчезло, SpringBoard остался PID 625, устройство осталось booted, число `panic-full-*` — 57 (без изменений). Автозапуск runtime по env присутствует только в `#if DEBUG` и не входит в Release IPA.
- **Sources pull-to-refresh.** Пользовательский краш на iOS 27 подтверждён отчётом `Sileo-lite-2026-12-29-211957.ips`: `SourcesViewController.refreshSources` → `value(forKey: "_badge")` → `NSUnknownKeyException` (private view removed). Все `_badge` KVC и `UIActivityIndicatorView.Style(rawValue: 5)` fatalError удалены; используются публичные `tabBarItem.badgeValue` и `UIRefreshControl`. Регрессия проверена на устройстве через DEBUG-only `SILEO_DEBUG_REFRESH_SOURCES=1`: в логах `DEBUG Sources refresh requested`, `DEBUG Sources refresh returned`, `Index refreshed: Sileo-lite Library :: 9 packages`, приложение осталось живо. Отдельный старый отчёт `...-210932.ips` показал `Dictionary(uniqueKeysWithValues:)` trap при дублях package ID; он устранён `CatalogSanitizer` и безопасным `uniquingKeysWith` в `RepoManager`.
- Публичная библиотека проверена HTTPS-запросами: `index.html`, `welcome.json`, `library.json` (9 пакетов), `repo/Packages`, `.deb` и `assets/icon.png` отдаются с кодом 200. После запуска финальной Debug-сборки Sources содержит один встроенный источник `Sileo-lite Library`, `isSystem=true`, каталог обновился до 9 пакетов, welcome загрузил 9. По логам подтверждены `Index refreshed: Sileo-lite Library :: 9 packages from Packages` и отсутствие дубликатов источника. Интерактивный визуальный осмотр по-прежнему недоступен без iPhone Mirroring.
- **Repository landing page:** `https://hayaralv.github.io/Sileo-lite/repo` → 301 → `repo/` 200; `repo/Packages` 200; `repo/debs/DemoGravity-2.0.0.deb` 200. Раньше `repo/` отдавал 404, потому что в каталоге не было `index.html`.
- **Install / Replace:** в compatibility `DownloadManager.queueStarted` теперь перезагружает экран установки, `APTWrapper.performOperations` сбрасывает `lockedForInstallation`/`queueStarted` после транзакции, а `PackageQueueButton` не блокируется устаревшим lock при `AppModel.isApplying == false`. Обычный набор тестов после изменения проходит (`TEST SUCCEEDED`). Визуальная проверка очереди на iPhone ограничена той же белой плашкой; она вынесена в [`ROADMAP.md`](ROADMAP.md), раздел 3a, как просил пользователь.

## Тестовые пакеты

`TestFixtures/make_fixtures.py` собирает настоящие ar/tar `.deb` и подписанный Ed25519 JSON-индекс:

- `library` — безопасный JS + конфигурация (база);
- `aurora` — JS с зависимостью от library, config полями;
- `quietnotes`, `palette` — configuration/resource-only;
- `unstable` — Suspicious (динамический селектор);
- `danger` — Blocked (eval);
- `native` — native dylib (runtime заблокирован);
- `future` — min iOS 99.0 (несовместим);
- `corrupt` — специально неверный SHA-256;
- `postinst` внутри артефактов — маркер, который не должен выполниться.

Публичный ключ лежит в `TestFixtures/repo/publickey.txt`, подпись — `index.json.sig`. Ключ генерируется заново при каждом запуске генератора и годится только для тестов.

Локальный импорт проверяется теми же настоящими `.deb` через **Settings → Sileo-lite → Import Local .deb…**. Для проверки зависимостей установите `library` (`Lumen Core`) перед `aurora` (`Aurora Accent`), либо соберите свой пакет с `Depends` через `Tools/build_sileolite_deb.py --depends`.
