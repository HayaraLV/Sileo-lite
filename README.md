# Sileo-lite

> [!WARNING]
> **beta0.0.1 — экспериментальная сборка, пока не пригодна к использованию.** Unsigned IPA не устанавливается обычным способом; kernel-функции могут привести к panic, перезапуску устройства или потере данных. Не использовать на основном устройстве. Только для разработки и тестирования.

Состав и ограничения релиза: [`Docs/RELEASE_NOTES_beta0.0.1.md`](Docs/RELEASE_NOTES_beta0.0.1.md). Unsigned IPA: [GitHub Release beta0.0.1](https://github.com/HayaraLV/Sileo-lite/releases/tag/beta0.0.1) — **пока не пригодна к использованию**.

Нативный менеджер твиков для iPhone 14 Pro (arm64, iOS 27), собранный как один Xcode-проект. **Разработчик — HayaraLV.** Актуальный интерфейс — оригинальный UIKit-UI Sileo из `Sources/Sileo/UI` (сториборд, XIB, все контроллеры и ресурсы), подключённый к собственному ядру Sileo-lite через адаптеры. В проекте нет демонстрационного каталога и фиктивных установок.

## Что реально работает

- **Kernel R/W** — `KernelRWBridge` вызывает lara-f2 `ds_run()` / `ds_is_ready()` из `Engine/lara/kexploit`, подписанные offset-профили загружаются через `RemoteProfileUpdater`.
- **RemoteCall** — `RemoteCallBridge` создаёт настоящую сессию `RemoteCall(process: "SpringBoard")`, проверяет её вызовом `getpid`, сериализует команды, задаёт таймауты, поддерживает отмену ожидающих команд, idempotency keys и одно ограниченное восстановление.
- **JavaScript-твики** — используются lara `JSTweakEngine` / `JSTweakParams` (JavaScriptCore → RemoteCall). Параметры из manifest/@param компилируются и передаются в рантайм.
- **Нижняя вкладка Runtime** — заменила неиспользуемую News. Показывает установленные JS-твики с переключателями, живой прогресс Kernel R/W (проценты/статус) и RemoteCall, кнопку «Start Kernel R/W + RemoteCall» с одним подтверждением, а также встроенные демо-`.deb`. Включение твика при остановленном рантайме предлагает поднять его и затем сразу запускает твик.
- **Репозитории** — HTTPS-индексы: плоский Debian `Packages` (plain/gzip/bzip2) и подписанный Sileo-lite `index.json` + detached Ed25519 `index.json.sig`. Реальные пакеты парсятся из ответа сервера; кеш индекса доступен офлайн.
- **Пакеты** — метаданные, версии, зависимости/конфликты/Provides, SHA-256, распаковка `.deb` (ar + tar, plain/gzip/bzip2), проверка манифеста, источник, подпись, архитектура и минимальная iOS.
- **Свои `.deb`** — **Settings → Sileo-lite → Import Local .deb…** или **Runtime → Import Local .deb…**: файл выбирается в «Файлах» или открывается через AirDrop / «Открыть в Sileo-lite». Также `.deb` можно положить в **Files → On My iPhone → Sileo-lite** — он появится в этом же списке. Локальный файл проходит ту же структурную/манифестную/статическую проверку и mock-песочницу; его SHA-256 вычисляется для транзакции, а устанавливается он той же транзакцией с backup/rollback. Источник у локального файла всегда **Unknown**, установка требует явного подтверждения; Suspicious — отдельного «Install Anyway», Blocked запрещён. Сам `.deb` не скачивается из сети, недостающие зависимости берутся из установленных пакетов или настроенных репозиториев.
- **Демо-твики** — в приложении есть два настоящих `.deb`-демо, которые заметно меняют экран: **Demo: Open Settings** и **Demo: Open Safari**. Они исполняются через Kernel R/W + RemoteCall и открывают выбранное приложение; bundle ID настраивается. Исходники и сборка — в [`DemoTweaks`](DemoTweaks/README.md).
- **Транзакции** — скачивание, проверка, анализ и распаковка в staging до любых изменений; журнал, атомарная замена каталогов, откат и восстановление при следующем запуске.
- **Безопасность** — Esprima AST-анализ JavaScript и отдельная mock-песочница на JavaScriptCore с лимитом шагов. Уровни Verified / Trusted / Unknown / Suspicious / Blocked не выдаются «по имени репозитория».
- **Экраны** — оригинальные Featured, Sources, Installed/Packages, Search, Package Details, Settings и очередь Downloads/попап Sileo; News заменена вкладкой Runtime. В Settings остался раздел `Sileo-lite`: Import Local .deb…, System Console, Logs, Security & Install Policy, Package Queue. В меню пакета добавлены `Sileo-lite: Inspect Security & Sandbox` и для установленных — `Sileo-lite Options` (runtime toggle, конфигурация, отчёт проверки). В About пункт `Developer & Thanks` открывает локальные благодарности без запросов к серверам Sileo. Всё оформлено в таблицах/цветах/иконках оригинального Sileo.
- **Брендинг** — видимые надписи Sileo заменены на Sileo-lite, внутренние имена классов оставлены для совместимости с оригинальным UI.
- **Логи** — категории, уровни, метки времени, поиск, фильтры, детали, экспорт в текст.

## Сборка и проверка

Требуется Xcode 26.6+ и подключённый iPhone 14 Pro с доверенным сертификатом разработчика.

```sh
xcodebuild -project Sileo-lite.xcodeproj -scheme Sileo-lite \
  -destination 'platform=iOS,id=<DEVICE_UDID>' \
  -derivedDataPath /tmp/SileoLiteDeviceDerived \
  -allowProvisioningUpdates build

xcodebuild -project Sileo-lite.xcodeproj -scheme Sileo-lite \
  -destination 'platform=iOS,id=<DEVICE_UDID>' \
  -derivedDataPath /tmp/SileoLiteDeviceDerived \
  -allowProvisioningUpdates test
```

В проекте только две цели: `Sileo-lite` и `Sileo-liteTests`. Simulator-цель удалена. Последняя проверка выполнена на физическом **iPhone 14 Pro, iOS 27.2.1 (24B156)**: приложение подписано, установлено и запущено; **36 обычных тестов прошли на устройстве**, ещё **1 opt-in live-тест** по умолчанию пропускается (запускается с `TEST_RUNNER_SILEO_LIVE_TWEAK_DEMO=1`). Локальный импорт тестовых `.deb` и открытие файла через URL подтверждены журналом приложения: один экран review, один проход inspection и `Transaction committed`.

> Важно: приложение не запускает kernel exploit автоматически. Откройте **Runtime → Start Kernel R/W + RemoteCall** (или **Settings → Sileo-lite → System Console**) и подтвердите действие. Live-проверка на этом iPhone подтвердила реальный `ds_run()`/libkrw (`selftest rc=0`) и RemoteCall-сессию SpringBoard. Если подходящего подписанного профиля/устройства/сборки нет, состояние честно станет ошибкой; имитации успеха нет. Создание `UIAlertController` из SpringBoard через текущий JS-мост оказалось нестабильным и было удалено из демо; безопасные демо открывают приложения.

## Структура

| Путь | Назначение |
|---|---|
| `Sileo-lite/Core/` | модели, менеджеры репозиториев/пакетов, верификатор, анализатор, песочница, локальный `.deb`-импорт, мосты, рантайм, настройки, диагностика, логи |
| `Sileo-lite/SileoUIKit/UI` | весь оригинальный UIKit UI из `Sources/Sileo/UI` + XIB |
| `Sileo-lite/SileoUIKit/Contrib` | оригинальные UI-хелперы Sileo (Dusk, WhiteBlur и др.) |
| `Sileo-lite/SileoCompat` | адаптеры оригинального UI к ядру Sileo-lite, меню Import/System/Logs/Policy/Options и локальные благодарности |
| `Sileo-lite/SileoCompat/SileoLiteHubViewController.swift` | нижняя вкладка Runtime: JS-твики, live-прогресс Kernel R/W/RemoteCall, демо-`.deb` |
| `Sileo-lite/App/` | UIKit AppDelegate, оригинальный `Main.storyboard` как корень окна, синхронизация с ядром, приём открытых `.deb` |
| `Sileo-lite/Info.plist` | явный Info.plist: Files sharing, in-place Documents, UTI/тип документа `.deb` |
| `Sileo-lite/LegacyUI_SwiftUI` | прежний собственный SwiftUI-UI; в цель не входит |
| `Sileo-lite/Engine/lara/` | реальные механизмы lara-f2: libkrw/ANE F2, offsets, RemoteCall, VFS/SBX/APFS, JSC-мост, respring |
| `Sileo-lite/EngineSupport/` | компактный адаптер владельца сессии `laramgr` для неизменённого `JSTweakEngine` |
| `Sileo-lite/Sources/` | исходные upstream-деревья, не компилируются в цель |
| `Sileo-lite/Resources/JavaScript/` | Esprima 4.0.1 (BSD-2-Clause) и лицензия |
| `TestFixtures/` | генератор и готовые тестовые `.deb`, подписанный индекс, публичный ключ |
| `DemoTweaks/` | исходники и готовые `.deb` для Demo: Open Settings / Open Safari |
| `Sileo-liteTests/` | 36 обычных тестов + 1 opt-in live-тест |
| `Docs/ARCHITECTURE.md`, `Docs/TESTING.md` | архитектура, границы и матрица проверок |
| `Docs/TWEAK_AUTHORING.md` | как собрать свой `.deb` для Sileo-lite и какие поля нужны |
| `Docs/CREDITS.md` | разработчик и полный список использованных проектов и авторов |
| `Docs/RELEASE_NOTES_beta0.0.1.md` | предупреждение, состав и известные ограничения beta0.0.1 |

## Границы, которые не скрываются

- **Форматы установки.** Установщик — собственный менеджер данных, а не dpkg. `control.tar` читается, но maintainer scripts (`preinst`/`postinst`/`prerm`/`postrm`) не выполняются. Пакеты с явным `SileoLite/manifest.json` поддерживаются для JavaScript, app-local resources и configuration. Native dynamic libraries, SpringBoard extensions и неизвестный runtime отклоняются: инъекции и загрузчика расширений в проекте нет.
- **Локальный импорт.** Import Local .deb… принимает Sileo-lite-совместимые пакеты (обязателен `SileoLite/manifest.json`). Это не универсальный установщик любых jailbreak-твиков из Cydia/Sileo: MobileSubstrate `.dylib`, SpringBoard extensions и native payload по-прежнему отклоняются. Local-артефакт не имеет подписи репозитория, поэтому его trust намеренно остаётся Unknown даже после успешных проверок. Если очередь уже содержит действия, импорт нужно отложить до её завершения/очистки.
- **Где лежат файлы.** Полезная нагрузка распаковывается только в `Application Support/SileoLite`. Системные каталоги через VFS не изменяются. Опасный `dz_zero_system_file_page` намеренно отключён и блокируется анализатором.
- **Сжатие.** Поддерживаются plain, gzip и bzip2. XZ и zstd не реализованы и отклоняются. XZ-декодер был отключён после аварийного завершения теста на физическом устройстве; код не должен вызывать liblzma.
- **Подписи.** Репозиторий может быть Verified только при проверенной Ed25519-подписи индекса закреплённого ключа. HTTPS-индекс без подписи — максимум Trusted (TOFU-пиннинг первого дайджеста). PGP/InRelease и подписи `.deb` не реализованы; это показывается как отсутствие проверенной подписи.
- **Песочница.** Это отдельный JSContext с mocks и только JS-возможностями, без C-моста к RemoteCall/libkrw/VFS/файлам. Она не является отдельным процессом, VM или антивирусом. Лимит шагов кооперативный (инструментированные циклы/функции), память жёстко не ограничена ОС. Score и Kernel Risk — оценки, а не предсказание kernel panic.
- **Live JS-демо.** В бета-версии проверены реальные `ds_run()`, libkrw selftest, RemoteCall и исполнение JS в SpringBoard. Создание и показ `UIAlertController` из SpringBoard через текущий мост при live-тесте привело к перезапуску SpringBoard, поэтому такое демо удалено. Встроенные демо открывают Settings/Safari через `SBApplicationController` + `SBUIController`; их финальная live-проверка не завершена из-за нестабильности устройства, поэтому считайте их экспериментальными.
- **iOS 27 SDK.** В окружении установлен Xcode 26.6 с SDK iOS 26.5. Deployment target проекта — 26.5, но целевое устройство работает на iOS 27.2.1 и именно на нём прогонялись тесты. lara-профили и backend рассчитаны на iOS 27.0–27.2.1; это не делает SDK 26.5 «SDK 27».
- **Respring.** Recommender централизован; автоматического respring нет. Явно подтверждённый respring показывает реальный WebKit payload из `Engine/lara/views/other/respring.swift` после остановки твиков и освобождения RemoteCall. Успех этого payload не гарантируется, и он не считается автоматически проверенным.
- **Совместимость пакетов.** `firmware`/`ios` и `sileo-lite` — виртуальные зависимости; версии сравниваются Debian-совместимым алгоритмом. Установка несовместимого или конфликтующего набора отклоняется до изменений.

## Быстрый сценарий

1. Подключить телефон, собрать и установить `Sileo-lite` (Team уже настроен в `project.yml`).
2. **Sources → +** (оригинальный экран): HTTPS URL индекса. Для подписанного Sileo-lite JSON также ввести Ed25519 public key.
3. **Search / Packages** → выбрать пакет → меню `More` → `Sileo-lite: Inspect Security & Sandbox` для проверки до установки.
4. **Нижняя вкладка Runtime** → **Start Kernel R/W + RemoteCall** → подтвердить. Прогресс, проценты и статусы обновляются на экране; после успеха появится **Runtime Ready**.
5. Добавить пакет в очередь и подтвердить `Confirm` в оригинальном попапе Downloads. Установка / обновление / удаление идут одной транзакцией ядра Sileo-lite.
6. **Runtime → Demo .deb Tweaks → Demo: Open Settings** → установить через обычный review → вернуться в Runtime и включить переключатель. Твик откроет Settings через SpringBoard RemoteCall. Аналогично работает **Demo: Open Safari**; bundle ID настраивается в Options.
7. **Runtime → Import Local .deb…** или **Settings → Sileo-lite → Import Local .deb…** → выбрать `.deb` / AirDrop → проверить отчёт → **Install** / **Replace** → подтвердить. Установленные JS-твики появляются в разделе **Installed JS Tweaks** вкладки Runtime.
8. **Settings → Sileo-lite → Logs** или **Runtime → Logs** для расследования; экспорт логов в файл.

Тестовые материалы и намеренно опасные сценарии находятся в [`TestFixtures/README.md`](TestFixtures/README.md).

Для локальной проверки в корне проекта лежат `LumenCore-1.3.0.deb` и `AuroraAccent-2.1.0.deb`; импортируйте сначала LumenCore, затем AuroraAccent. Как собрать свой пакет с зависимостями в `control` — см. [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md).

## Разработчик и благодарности

Разработчик Sileo-lite — **HayaraLV**. Оригинальный интерфейс принадлежит **Sileo Team** и участникам Sileo; движок — **lara-f2 (Ping-2o)**, **lara (rooootdev)**, **MinePlayer16 / JavaScript-движок** и **Terminus / Revealer Team**; также используются работы **opa334**, **Alfie CG**, **Siguza**, **kolbicz / Cyanide**, **RomashkaTea / Fluidity**, **ryannair05 / Cylinder-Reborn**, **PUC-Rio / Lua** и авторов UI-библиотек. Полный список с ссылками доступен в приложении: **Settings → About → Developer & Thanks → Acknowledgements & Licenses**, а также в [`Docs/CREDITS.md`](Docs/CREDITS.md). Экран благодарностей полностью локальный и не обращается к `sileo-team.json` или другим серверам Sileo.
