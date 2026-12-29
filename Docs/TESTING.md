# Проверка

## На физическом устройстве

Выполнено на подключённом **iPhone 14 Pro (iPhone15,2), iOS 27.2.1 (24B156)**:

```sh
xcodebuild -project Sileo-lite.xcodeproj -scheme Sileo-lite -configuration Debug \
  -destination 'platform=iOS,id=00008120-000154C81AD0C01E' \
  -derivedDataPath /tmp/SileoLiteDeviceDerived -allowProvisioningUpdates test
```

Итог: `TEST SUCCEEDED`, **35 тестов, 0 падений**. Сборка подписана Apple Development, установлена и запущена на устройстве; процесс остаётся запущенным.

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
| восстановление прерванной транзакции | `PackageManagerTests` |
| AST: безопасный JS, eval, бесконечный цикл, утечка таймеров, динамический селектор, VFS-ноль, неизвестные функции, ошибки синтаксиса, callback | `SecurityAnalyzerTests` |
| sandbox: mock API, лимит шагов/рекурсии, запрет VFS, симуляция таймеров | `SandboxSimulationTests` |

## Не проверено автоматически

- Успешный запуск kernel exploit/ANE backend на конкретном устройстве: он не стартует автоматически. Требуется явное действие **Initialize Kernel R/W**; итог зависит от signed profile, билда, состояния устройства и исходника эксплойта.
- Живая сессия SpringBoard RemoteCall и выполнение реального JS-твика против SpringBoard.
- Фактический respring: payload показывается только после явного подтверждения и зависит от SpringBoard.
- Реальные сторонние репозитории с PGP, xz/zstd, maintainer scripts или native payload — такие форматы должны быть отклонены/помечены, а не объявлены совместимыми.
- Интерактивное визуальное прохождение экранов импорта и благодарностей не проверялось: на Hackintosh iPhone Mirroring недоступен. Проверены сборка, 35 unit-тестов на устройстве, установка/запуск, наличие Info.plist-ключей, открытие настоящего `.deb` через URL, лог приложения (`Loaded local .deb review`, один `Inspected local .deb`) и успешный `Transaction committed` для локальных LumenCore и AuroraAccent.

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
