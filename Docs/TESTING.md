# Проверка

## На физическом устройстве

Выполнено на подключённом **iPhone 14 Pro (iPhone15,2), iOS 27.2.1 (24B156)**:

```sh
xcodebuild -project Sileo-lite.xcodeproj -scheme Sileo-lite -configuration Debug \
  -destination 'platform=iOS,id=00008120-000154C81AD0C01E' \
  -derivedDataPath /tmp/SileoLiteDeviceDerived -allowProvisioningUpdates test
```

Итог: `TEST SUCCEEDED`, **42 обычных теста, 0 падений**; **7 opt-in live-тестов** пропускаются без `TEST_RUNNER_SILEO_LIVE_TWEAK_DEMO=1`. Сборка подписана Apple Development, установлена и запущена на устройстве.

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
| IPA не содержит ни одного `.deb`; визуалы поставляются только репозиторием | `PackageManagerTests.testAppBundleShipsNoTweakDebPackages` |
| локальный Install не блокируется чужой очередью; после успеха заменяются только queue-действия для изменённых пакетов | `PackageManagerTests.testLocalInstallAllowsUnrelatedQueueAndSupersedesOnlyMatchingActions` |
| `sileo_icon_orbit_*` известны анализатору, запрашивают permission и исполняются в mock-песочнице | `SecurityAnalyzerTests` |
| встроенная библиотека пере-пинит изменённый unsigned index; пользовательский источник при смене digest остаётся Unknown | `RepositoryTests` |
| `on_cleanup` выполняется при stop, bridge-вызовы внутри cleanup разрешены | `JSTweakEngineTests` |
| дубли package ID в каталоге схлопываются по source+package (keep newest) | `CatalogSanitizerTests` |
| восстановление прерванной транзакции | `PackageManagerTests` |
| AST: безопасный JS, eval, бесконечный цикл, утечка таймеров, динамический селектор, VFS-ноль, неизвестные функции, ошибки синтаксиса, callback | `SecurityAnalyzerTests` |
| sandbox: mock API, лимит шагов/рекурсии, запрет VFS, симуляция таймеров | `SandboxSimulationTests` |

## Live-проверка и ограничения

- На этом iPhone вручную/opt-in live-тестом подтверждены реальные `ds_run()`/libkrw (`selftest rc=0`), RemoteCall-сессия SpringBoard и исполнение JavaScript в SpringBoard. Kernel R/W и RemoteCall не стартуют автоматически; итог зависит от signed profile, билда и состояния устройства.
- Background/foreground live-тест выполнил те же методы AppModel, что вызывает AppDelegate: persistent-твики с `background: restore` останавливаются, RemoteCall уничтожается, вызывается `ds_suspend_carrier()`. Твики с `background: persist` намеренно оставляют native-эффект в SpringBoard. Затем foreground вызвал `ds_resume_carrier()` (`rc=0`) и пересоздал RemoteCall без повторного `ds_run()`. После теста выполнен полный teardown; новых `panic-full-*.ips` не появилось.
- Gravity 2.0.0 live-тест через JavaScriptCore вызвал `sileo_gravity_apply` в режиме `tilt`; upstream-лог нового Larp core подтвердил 35 Home Screen иконок, physics behaviors и `Tilt & Shake enabled`. После короткой паузы `engine.stop` запустил `on_cleanup` → `sileo_gravity_stop`; лог подтвердил восстановление иконок до teardown. Устройство осталось подключено, новых panic-логов нет.
- Snow, Icon Shapes (13 иконок), Icon Bounce, Cylinder и Sileo Orbit проверены live через JS bridge: каждая функция применила native-эффект и вернула `true`, затем `on_cleanup` снял эффект и вернул `true` до teardown. Для Sileo Orbit лог: `sileo_icon_orbit_apply -> ok: Sileo Orbit applied...`, затем `sileo_icon_orbit_stop -> ok: Sileo Orbit removed.` и `LIVE_ORBIT_STOP=true`.
- Проверено, что Gravity и Sileo Orbit с `background: persist` переживают `RemoteCallBridge.suspendForBackground()`: после suspension cleanup не выполнился, оба эффекта остались в SpringBoard; после foreground RemoteCall пересоздался, и только явный `engine.stop` выполнил cleanup Gravity и Sileo Orbit. Live-тест завершился `TEST SUCCEEDED` без новых crash/panic отчётов.
- Live-тест с созданием `UIAlertController` из SpringBoard через текущий JS-мост был нестабильным (SpringBoard перезапустился), поэтому alert-демо удалено. Ранние демо Open Settings/Open Safari, проверявшие `UIApplication.openURL:options:completionHandler:`, удалены из поставки и репозитория.
- Первый live-лог включения демо показал `LSApplicationWorkspace is unavailable`, а `SBUIController` в iOS 27 отсутствует. Финальный live-тест при `SBLockScreenManager.isUILocked = 0` выполнил `UIApplication.openURL:options:completionHandler:` и реально запустил `MobileSafari.app/MobileSafari`; это подтверждено списком процессов устройства.
- Реальные сторонние репозитории с PGP, xz/zstd, maintainer scripts или native payload — такие форматы должны быть отклонены/помечены, а не объявлены совместимыми.
- Интерактивное визуальное прохождение экранов импорта, Runtime, welcome и благодарностей не проверялось: на Hackintosh iPhone Mirroring недоступен. Проверены сборка, 42 обычных unit-теста на устройстве, установка/запуск, наличие Info.plist-ключей, открытие настоящего `.deb` через URL, лог приложения (`Loaded local .deb review`, один `Inspected local .deb`) и успешный `Transaction committed` для локальных LumenCore и AuroraAccent (до удаления этих тестовых пакетов из поставки). Запуск MobileSafari, Gravity и Sileo Orbit подтверждены отдельными live-тестами.
- Opt-in live-тесты запускаются только явным флагом `TEST_RUNNER_SILEO_LIVE_TWEAK_DEMO=1`; обычный прогон их пропускает. Сейчас их семь: доступность SpringBoard-биндингов, реальный запуск Safari через `UIApplication.openURL:options:completionHandler:`, background/foreground цикл carrier+RemoteCall, Gravity 2.0.0 apply/cleanup, Snow/Icon Shapes/Icon Bounce/Cylinder/Sileo Orbit, Gravity+Sileo Orbit при RemoteCall suspension и destructive respring teardown.
- Destructive respring-тест `testLiveRespringTearsDownBeforeShowingPayload` подтвердил реальный сценарий: после teardown (`lifecycle teardown (respring)` + `RemoteCall and kernel context torn down`) тестовый хост показал настоящий WebKit payload; SpringBoard перезапустился с PID 37 на 625, приложение после respring завершилось. `xcodebuild` при этом ожидаемо теряет runner и показывает failed — это не провал teardown. В `systemCrashLogs` число `panic-full-*` осталось 57, самый свежий файл — 04:56; новых panic после respring нет и спустя несколько минут устройство остаётся booted. Для обычного прогона тест пропускается.
- Реальный OS background + SIGKILL без respring: Debug-сборка запущена с DEBUG-only `SILEO_DEBUG_AUTOSTART_RUNTIME=1`, дождались `kernel=ready remote=connected`, затем host вывел Sileo-lite в фон через `devicectl ... process launch com.apple.mobilesafari`. В логе появились `Application entered background; suspending runtime carrier`, `lifecycle background: suspending RemoteCall/carrier` и `RemoteCall suspended for background`. После этого процесс Sileo-lite (PID 714) получил SIGKILL; приложение исчезло, SpringBoard остался PID 625, устройство осталось booted, число `panic-full-*` — 57 (без изменений). Автозапуск runtime по env присутствует только в `#if DEBUG` и не входит в Release IPA.
- **Sources pull-to-refresh.** Пользовательский краш на iOS 27 подтверждён отчётом `Sileo-lite-2026-12-29-211957.ips`: `SourcesViewController.refreshSources` → `value(forKey: "_badge")` → `NSUnknownKeyException` (private view removed). Все `_badge` KVC и `UIActivityIndicatorView.Style(rawValue: 5)` fatalError удалены; используются публичные `tabBarItem.badgeValue` и `UIRefreshControl`. Регрессия проверена на устройстве через DEBUG-only `SILEO_DEBUG_REFRESH_SOURCES=1`: в логах `DEBUG Sources refresh requested`, `DEBUG Sources refresh returned`, `Index refreshed: Sileo-lite Library :: 6 packages`, приложение осталось живо. Отдельный старый отчёт `...-210932.ips` показал `Dictionary(uniqueKeysWithValues:)` trap при дублях package ID; он устранён `CatalogSanitizer` и безопасным `uniquingKeysWith` в `RepoManager`.
- Публичная библиотека проверена HTTPS-запросами: `index.html`, `welcome.json`, `library.json` (**6 пакетов**), `repo/Packages`, `DemoSileoOrbit-1.0.0.deb` и `assets/icon.png` отдаются с кодом 200; старые `DemoOpenSafari-1.2.0.deb` и `LumenCore-1.3.0.deb` теперь 404. После запуска Debug-сборки Sources содержит один встроенный источник `Sileo-lite Library`, `isSystem=true`, каталог обновился до 6, welcome загрузил 6. По логам подтверждены `Index refreshed: Sileo-lite Library :: 6 packages from Packages` и отсутствие дубликатов источника. Интерактивный визуальный осмотр по-прежнему недоступен без iPhone Mirroring.
- **Repository landing page:** `https://hayaralv.github.io/Sileo-lite/repo` → 301 → `repo/` 200; `repo/Packages` 200; `repo/debs/DemoGravity-2.0.0.deb` 200. Раньше `repo/` отдавал 404, потому что в каталоге не было `index.html`.
- **Install / Replace:** в compatibility `DownloadManager.queueStarted` теперь перезагружает экран установки, `APTWrapper.performOperations` сбрасывает `lockedForInstallation`/`queueStarted` после транзакции, а `PackageQueueButton` не блокируется устаревшим lock при `AppModel.isApplying == false`. Обычный набор тестов после изменения проходит (`TEST SUCCEEDED`). Визуальная проверка очереди на iPhone ограничена той же белой плашкой; она вынесена в [`ROADMAP.md`](ROADMAP.md), раздел 3a, как просил пользователь.
- **Packages теперь показывает репозиторий.** Причина жалобы «Sileo не видит твики»: в оригинальном storyboard вкладка Packages была жёстко установлена на `--installed` и показывала только установленные пакеты; новые пакеты каталога были доступны только через Search/источник. `packagesLoadIdentifier` для Packages очищен. Debug-хук `SILEO_DEBUG_SHOW_PACKAGES=1` выбрал вкладку, после чего лог показал `Package list loaded :: identifier= count=6`. Таким образом на устройстве подтверждено, что UI-модель Packages получает весь каталог, а не только installed.
- **Локальный `.deb` и очередь.** Причина серой кнопки Install: `SileoLocalPackageReviewController` отключал её при любом непустом `AppModel.shared.queue`. Очередь больше не блокирует локальный импорт (блокируют только `Blocked`-пакет и идущая транзакция). После успешной локальной установки AppModel удаляет только queue-действия для пакетов, изменившихся в этой транзакции. На устройстве после build 7 debug-хук `SILEO_DEBUG_OPEN_LOCAL_DEB=DemoGravity-1.0.0.deb` открыл review при `queue=4`; лог подтвердил `Local review install button :: title=Replace enabled=true queue=4 applying=false trust=Unknown`. Пустая очередь для локального импорта больше не требуется. Затем реально выполнены локальные установки Gravity 1.0.0 и Sileo Orbit 1.0.0 при активной очереди (`Package transaction completed`), очередь 4→3→2, удалены только совпавшие queue-действия, а Icon Bounce и Icon Shapes остались. Установленный Sileo Orbit был включён и применён (`Tweak enabled`, `sileo_icon_orbit_apply -> ok`).
- **Встроенные Install/Update без popup.** `DownloadManager.add` для `.installations`/`.upgrades` сразу вызывает `AppModel.applyBuiltInQueueActions`, а `Update All` применяет только update-действия. На устройстве `SILEO_DEBUG_APPLY_UPDATES=1` дал `Package transaction completed` и `Built-in action completed :: update com.hayaralv.demo.gravity 2.0.0`; pending install-действия очереди не тронуты. `SILEO_DEBUG_INSTALL_FROM_REPO=com.hayaralv.demo.iconbounce` установил пакет напрямую (`Built-in action completed :: install ...`), после чего через встроенный UI/репозиторий установились Cylinder, Icon Shapes и Snow. `SILEO_DEBUG_REPO_COUNT=1` подтвердил `repository category count :: Tweaks=6`, то есть установленный Orbit больше не выпадает из списка репозитория.
- **Orbit cleanup после потери RemoteCall.** При выключении твика runtime теперь пробует переподключить RemoteCall перед `engine.stop`; если сессия недоступна, cleanup помечается pending и выполняется после следующего соединения. При подключении с выключенным/удалённым Orbit вызывается идемпотентный `forceOrbitStop`. На устройстве после сбоя reconnect в логе было `Sileo Orbit cleanup checked :: disabled`; следующий connect снял старый overlay. Realtime-перетаскивание ползунков пока не реализовано и вынесено в roadmap.
- **Panic-наблюдения.** В `systemCrashLogs` есть `panic-full-2026-12-29-221810.0002.ips` (`sbflush`, 22:18, до build 8) и `panic-full-2026-12-29-225237.0002.ips` (`sbflush`, 22:52, во время тестового SIGKILL процесса с активным RemoteCall). Второй инцидент произошёл при принудительном завершении из нашего тестового запуска, не при обычной работе UI; после него тесты выполнялись без убийства процесса с активным RemoteCall. Счётчик `panic-full` — 59. Добавлен suspend на `willResignActive`, но SIGKILL без callback остаётся принципиальным риском.
- **Build 9: UI и Runtime.** Debug-хук аудита подтвердил `tabs=["Избранные", "Sources", "Packages", "Поиск"]`, `settingsSections=6`, `tweakRows=7` (6 установленных твиков + строка Runtime). Два вызова preflight дали `first=true second=true kernel=ready remote=connected`, в логах `Runtime already ready; skipping startup`. Это подтверждает отсутствие повторного `ds_run`. (В build 10 список твиков из меню убран — см. ниже.)
- **Build 9: удаление и иконки.** Шесть накопившихся queue-удалений применились одной транзакцией: `6 package(s) changed`, `Built-in action completed :: remove ...`, installed и queue пусты. Альтернативная иконка `OG` установилась с `error=none`, возврат `stock` — тоже `error=none`. В сборке 28 alternate icon keys.
- **Build 9: stack overflow.** Приложение падало с `Thread stack size exceeded` в цепочке `RepoManager.repoList → Repo.init → installedPackages → RepoManager.repoList`. `Repo.reloadInstalled` теперь читает установленные пакеты напрямую из `AppModel`, разрывая рекурсию.
- **Build 10: пакетные контролы и Runtime-меню.** `PackageViewController` строит для установленного JS-твика switch (persistent), **Run** (action) и **Change** (при непустом `config`) из manifest и состояния `AppModel`; при включении с незапущенным Runtime вызывается тот же идемпотентный `ensureRuntimeReady`. `SettingsViewController` для секции профиля возвращает заголовок **Runtime** и одну строку (`numberOfRowsInSection(5)` == 1). Обычный прогон build 10: `TEST SUCCEEDED`, **49 выполнено, 7 live пропущено, 42 прошло, 0 падений**. Debug build 10 установлен на iPhone и запущен с `SILEO_DEBUG_SHOW_PACKAGES=1`: лог `DEBUG Packages tab selected :: index=2`, затем `Package list loaded :: identifier= count=6`. На устройстве установлен Sileo Orbit 1.0.0 (enabled=false), очередь пуста; Runtime не запускался. Визуальное прохождение карточки пакета на устройстве не выполнялось (iPhone Mirroring недоступен); проверены компиляция, unit-тесты, запуск и собранный IPA. Panic count после запуска — 59, новых crash/panic нет.
- **Репозиторий и миграция.** На устройстве после установки build 6: автоматически удалены 4 старых встроенных тестовых пакета (`opensafari`, `openapp`, `fixtures.aurora`, `fixtures.library`), устаревшие reinstall-действия очереди удалены (`Removed stale queued actions`), остался только явно поставленный пользователем queue-item. После публикации нового репозитория каталог и welcome обновились до 6, встроенный источник получил 6 пакетов. Старый Gravity 1.0.0 остался установленным и доступен как обновление до 2.0.0 из репозитория. Для встроенного источника смена unsigned digest пере-пинивается, иначе после публикации он оставался в `indexChangedSincePin` и мог выглядеть сломанным; пользовательские источники по-прежнему получают предупреждение и trust Unknown.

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
