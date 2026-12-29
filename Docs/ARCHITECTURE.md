# Архитектура Sileo-lite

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
      ├─ KernelRWBridge ─ ds_run / ds_* (libkrw lara-f2), RemoteProfileUpdater
      ├─ RemoteCallBridge ─ RemoteCall + сериализованная очередь
      ├─ RespringManager ─ WebKit payload из lara (только явное согласие)
      └─ DiagnosticsCenter ─ реальные состояния подсистем
```

## Интеграция lara

Ядро системных механизмов взято из `Sileo-lite/Engine/lara`: каталог `kexploit` (включая `TaskRop`, `pe`, libkrw и ANE-шаблоны) компилируется в устройство-цель; Swift-мост `RemoteProfileUpdater`, JS-мост `JSTweakEngine` и `JSTweakParams`, а также `respring.swift` переиспользуются. `EngineSupport/EngineSupport.swift` предоставляет минимальный `laramgr`-владелец сессии, который нужен неизменённому `JSTweakEngine`, и вызывает реальные C-функции; в нём нет подделывания успешных состояний.

- `KernelRWBridge` не выставляет Ready до `ds_run() == 0 && ds_is_ready()`.
- `RemoteCallBridge` не выставляет Connected без реального `RemoteCall(process:)` и последующего `getpid`.
- Ошибки, отсутствие signed profile, неподходящий билд или сеть отражаются как ошибочные/недоступные состояния.

## Пакетный формат Sileo-lite

`.deb` — стандартный ar-контейнер с `debian-binary`, `control.tar*`, `data.tar*`; tar-записи проверяются до записи на диск. Ссылки, устройства, абсолютные пути, `..`, дубликаты и чрезмерные размеры отклоняются. В `data.tar` обязателен `SileoLite/manifest.json` schema 1; для JS — UTF-8 entry point `.js` не более 2 MiB. Контрольные и data-архивы могут быть plain/gzip/bzip2; xz/zstd не поддерживаются.

Manifest задаёт id/version/name/runtime/entryPoint/config/permissions/minIOS. Version и id сверяются с индексом, `control` — с индексом. Для `native-library`, `springboard-extension` и `unknown` проверка `runtime` падает, установка блокируется. `resource` и `configuration` реально устанавливаются и удаляются как app-local данные, но не меняют системные процессы.

Установка идёт в staging внутри `transactions/<uuid>/new`; исходные версии переносятся в `backup`, затем новая версия — в `installed/<package>`, журнал помечается committed, обновляется `installed.json` и история. При сбое до committed выполняется rollback; при следующем старте `PackageManager` завершает/откатывает транзакцию по `transaction.json`.

### Локальный `.deb`

`LocalDebPackage` разбирает `ar`, `control.tar*` и `data.tar*`, читает `control` и `SileoLite/manifest.json`, строит `PackageRecord` с синтетическим источником `local://SileoLite/Imports` и фактическими SHA-256/размером. Зависимости, конфликты, Provides и Replaces берутся из `control`; `Depends`/`Pre-Depends` поддерживаются. Для root-пакета `PackageManager.inspectLocalDeb` использует тот же `inspectDownloaded`, что и для репозиториев. В `execute` байты локального пакета передаются через `localArtifacts`, поэтому скачивания по URL не происходит; зависимости при этом разрешаются и скачиваются обычным путём из установленных пакетов или кэша/репозиториев.

Локальная установка — отдельный путь с явным подтверждением: `confirmedLocalImport` требуется даже для Unknown, а для Suspicious дополнительно нужен `allowLocalSuspiciousOverride`. Blocked отклоняется всегда. Пока в очереди есть действия, импорт не начинается; после успеха `AppModel` обновляет installed/history/runtime и сохраняет конфигурацию заменяемой версии. UI: `SileoLocalImportViewController` (список `.deb` в Documents), `SileoLocalPackageReviewController` (отчёт и confirm), `UIDocumentPicker` и приём файла через `application(_:open:)`. Files sharing и UTI объявлены в явном `Sileo-lite/Info.plist`.

## Доверие

1. Ed25519-подпись индекса проверена закреплённым public key → базовый уровень Verified.
2. HTTPS + совпавший сохранённый SHA-256 индекса → Trusted (без криптографической подписи).
3. Неподписанный localhost/новый неподтверждённый источник или неполный анализ → Unknown.
4. High findings → Suspicious; critical или провал проверки → Blocked.
5. Локальный `.deb` — всегда Unknown: его SHA-256 доказывает целостность файла, но не личность разработчика.

Подпись не «повышает» пакет после статического анализа: итоговый уровень — минимум из проверки и анализа. Unknown/Suspicious требуют явного override; Blocked нельзя установить. Это оценка риска, не гарантия безопасности.

## Песочница и JS

Парсер Esprima 4.0.1 (vendored, лицензия рядом) строит настоящее AST; анализ идёт по вызовам, селекторам, циклам, таймерам, try/throw и динамическим вызовам. Runtime Simulation выполняет инструментированный скрипт в отдельном JSContext с mock-реализациями `log`, `r_pref_*`, `r_class/sel/responds/nsstr`, `r_msg2`, таймерами и запрещённым `dz_zero_system_file_page`. Доступа к C-мосту, RemoteCall, libkrw, VFS или файлам в этом контексте нет. Лимит шагов ограничивает циклы/рекурсию; жёсткой ОС-изоляции памяти и отдельного процесса нет — это явно показывается в UI.

## Интерфейс

Активное приложение стартует с `SileoLiteAppDelegate` и оригинального `Main.storyboard`: Featured, Sources, Installed/Packages, Search, Package Details, Downloads/попап, Settings. News заменён на вкладку **Runtime** (`SileoLiteHubViewController`) с установленными JS-твиками, live-статусами Kernel R/W/RemoteCall, единым запуском рантайма и встроенными демо-`.deb`. Все контроллеры и XIB взяты из `SileoUIKit/UI`; оригинальный backend не компилируется. `SileoCompat` подменяет модели и менеджеры Sileo на `AppModel`, `PackageManager`, `RepositoryManager`, `TweakRuntimeManager`, `KernelRWBridge` и `RemoteCallBridge`.

В Settings добавлен раздел `Sileo-lite`: Import Local .deb…, System Console (реальные состояния Kernel R/W, RemoteCall, подписанного профиля, диагностика и respring), Logs, Security & Install Policy, Package Queue. В пакетном меню — Security & Sandbox и Options установленного пакета. `SileoTeamViewController` больше не обращается к `sileo-team.json`: он показывает встроенный `SileoCredits` и полный текст acknowledgements через оригинальный `LicenseViewController`. Видимые надписи Sileo заменены на Sileo-lite; внутренние имена классов оставлены для совместимости. Прежний SwiftUI-интерфейс лежит в `LegacyUI_SwiftUI` и в цель не входит.
