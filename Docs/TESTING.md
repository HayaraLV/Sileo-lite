# Проверка

## На физическом устройстве

Выполнено на подключённом **iPhone 14 Pro (iPhone15,2), iOS 27.2.1 (24B156)**:

```sh
xcodebuild -project Sileo-lite.xcodeproj -scheme Sileo-lite -configuration Debug \
  -destination 'platform=iOS,id=00008120-000154C81AD0C01E' \
  -derivedDataPath /tmp/SileoLiteDeviceDerived -allowProvisioningUpdates test
```

Итог: `TEST SUCCEEDED`, **39 обычных тестов, 0 падений**; **5 opt-in live-тестов** пропускаются без `TEST_RUNNER_SILEO_LIVE_TWEAK_DEMO=1`. Сборка подписана Apple Development, установлена и запущена на устройстве.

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
| встроенные демо `DemoOpenApp`/`DemoOpenSafari`/`DemoGravity` проходят проверку и mock-песочницу | `PackageManagerTests` |
| `on_cleanup` выполняется при stop, bridge-вызовы внутри cleanup разрешены | `JSTweakEngineTests` |
| восстановление прерванной транзакции | `PackageManagerTests` |
| AST: безопасный JS, eval, бесконечный цикл, утечка таймеров, динамический селектор, VFS-ноль, неизвестные функции, ошибки синтаксиса, callback | `SecurityAnalyzerTests` |
| sandbox: mock API, лимит шагов/рекурсии, запрет VFS, симуляция таймеров | `SandboxSimulationTests` |

## Live-проверка и ограничения

- На этом iPhone вручную/opt-in live-тестом подтверждены реальные `ds_run()`/libkrw (`selftest rc=0`), RemoteCall-сессия SpringBoard и исполнение JavaScript в SpringBoard. Kernel R/W и RemoteCall не стартуют автоматически; итог зависит от signed profile, билда и состояния устройства.
- Background/foreground live-тест выполнил те же методы AppModel, что вызывает AppDelegate: persistent-твики останавливаются, RemoteCall уничтожается, вызывается `ds_suspend_carrier()`. Затем foreground вызвал `ds_resume_carrier()` (`rc=0`) и пересоздал RemoteCall без повторного `ds_run()`. После теста выполнен полный teardown; новых `panic-full-*.ips` не появилось.
- Gravity live-тест через JavaScriptCore вызвал `sileo_gravity_apply`; upstream-лог подтвердил 9 Home Screen иконок и установку physics behaviors. После короткой паузы `engine.stop` запустил `on_cleanup` → `sileo_gravity_stop`; лог подтвердил восстановление 9 иконок до teardown. Устройство осталось подключено, новых panic-логов нет.
- Live-тест с созданием `UIAlertController` из SpringBoard через текущий JS-мост был нестабильным (SpringBoard перезапустился), поэтому alert-демо удалено. В приложении остались демо, открывающие Settings/Safari через `UIApplication.openURL:options:completionHandler:`.
- Первый live-лог включения демо показал `LSApplicationWorkspace is unavailable`, а `SBUIController` в iOS 27 отсутствует. Финальный live-тест при `SBLockScreenManager.isUILocked = 0` выполнил `UIApplication.openURL:options:completionHandler:` и реально запустил `MobileSafari.app/MobileSafari`; это подтверждено списком процессов устройства.
- Фактический respring: payload показывается только после явного подтверждения и зависит от SpringBoard. Полный teardown до payload реализован и проверен отдельно; сам WebKit respring и последующее закрытие приложения ещё нужно прогнать как отдельный live-сценарий, прежде чем считать исходный panic-репро закрытым на 100%.
- Реальные сторонние репозитории с PGP, xz/zstd, maintainer scripts или native payload — такие форматы должны быть отклонены/помечены, а не объявлены совместимыми.
- Интерактивное визуальное прохождение экранов импорта, Runtime, welcome и благодарностей не проверялось: на Hackintosh iPhone Mirroring недоступен. Проверены сборка, 39 обычных unit-тестов на устройстве, установка/запуск, наличие Info.plist-ключей, открытие настоящего `.deb` через URL, лог приложения (`Loaded local .deb review`, один `Inspected local .deb`) и успешный `Transaction committed` для локальных LumenCore и AuroraAccent. Запуск MobileSafari и Gravity подтверждены отдельными live-тестами.
- Opt-in live-тесты запускаются только явным флагом `TEST_RUNNER_SILEO_LIVE_TWEAK_DEMO=1`; обычный прогон их пропускает. Сейчас их пять: доступность SpringBoard-биндингов, реальный запуск Safari через `UIApplication.openURL:options:completionHandler:`, background/foreground цикл carrier+RemoteCall, Gravity apply/cleanup и destructive respring teardown.
- Destructive respring-тест `testLiveRespringTearsDownBeforeShowingPayload` подтвердил реальный сценарий: после teardown (`lifecycle teardown (respring)` + `RemoteCall and kernel context torn down`) тестовый хост показал настоящий WebKit payload; SpringBoard перезапустился с PID 37 на 625, приложение после respring завершилось. `xcodebuild` при этом ожидаемо теряет runner и показывает failed — это не провал teardown. В `systemCrashLogs` число `panic-full-*` осталось 57, самый свежий файл — 04:56; новых panic после respring нет и спустя несколько минут устройство остаётся booted. Для обычного прогона тест пропускается.
- Реальный OS background + SIGKILL без respring: Debug-сборка запущена с DEBUG-only `SILEO_DEBUG_AUTOSTART_RUNTIME=1`, дождались `kernel=ready remote=connected`, затем host вывел Sileo-lite в фон через `devicectl ... process launch com.apple.mobilesafari`. В логе появились `Application entered background; suspending runtime carrier`, `lifecycle background: suspending RemoteCall/carrier` и `RemoteCall suspended for background`. После этого процесс Sileo-lite (PID 714) получил SIGKILL; приложение исчезло, SpringBoard остался PID 625, устройство осталось booted, число `panic-full-*` — 57 (без изменений). Автозапуск runtime по env присутствует только в `#if DEBUG` и не входит в Release IPA.
- Публичная библиотека проверена HTTPS-запросами: `index.html`, `welcome.json`, `library.json` (5 пакетов), `repo/Packages`, `.deb` и `assets/icon.png` отдаются с кодом 200; SHA-256 скачанного `DemoGravity-1.0.0.deb` совпал с `library.json`. Welcome-экран и загрузка данных сайта проверяются по логам приложения после установки финальной Debug-сборки; интерактивный визуальный осмотр по-прежнему недоступен без iPhone Mirroring.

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
