# Sileo-lite

> [!WARNING]
> **v1.0.0 — stable release для протестированных сценариев.** Unsigned IPA не устанавливается обычным способом; kernel-функции могут привести к panic, перезапуску устройства или потере данных. Известные ограничения lara (включая риск `sbflush` при forceful kill с активным RemoteCall и watchdog в неверно упорядоченном live-прогоне) сохраняются. Используйте тестовое устройство и backup.

Состав и ограничения релиза: [`Docs/RELEASE_NOTES_v1.0.0.md`](Docs/RELEASE_NOTES_v1.0.0.md). Unsigned IPA (v1.0.0, build 13): [GitHub Release v1.0.0](https://github.com/HayaraLV/Sileo-lite/releases/tag/v1.0.0).

**Поддержка:** все устройства на **iOS 27.0–27.2.1**. Протестировано на **iPhone 16 Pro и iPhone 14 Pro (оба на iOS 27.2.1)**.

Публичная библиотека и приветствие: [hayaralv.github.io/Sileo-lite/](https://hayaralv.github.io/Sileo-lite/). Исходники страницы — в [`site/`](site/), план развития (включая отложенный in-app JS→deb builder) — в [`Docs/ROADMAP.md`](Docs/ROADMAP.md).

**Инструкция по созданию твиков:** [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md) — способы твиков, manifest, `config`, cleanup, сборка `.deb`, установка и проверка на устройстве.

> [!TIP]
> **Пишете твик и не знаете, с чего начать?** Полная инструкция разработчика — [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md): все способы (`action`/`persistent`/native visual bridges/RemoteCall), manifest, параметры и цвета, cleanup, сборка `.deb`, установка, публикация в библиотеку и проверка на устройстве.

Нативный менеджер твиков для всех устройств на **iOS 27.0–27.2.1** (arm64), собранный как один Xcode-проект. **Разработчик — HayaraLV.** Протестировано на **iPhone 16 Pro и iPhone 14 Pro (оба на iOS 27.2.1)**. Актуальный интерфейс — оригинальный UIKit-UI Sileo из `Sources/Sileo/UI` (сториборд, XIB, все контроллеры и ресурсы), подключённый к собственному ядру Sileo-lite через адаптеры. В проекте нет демонстрационного каталога и фиктивных установок.

## Разработчикам твиков

**Вся справка по созданию твиков — в [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md).** Там описаны все доступные способы и возможности:

- `action` и `persistent` JavaScript-твики, `config`, `on_cleanup` и `background: persist`;
- все нативные визуальные bridge-функции: Gravity (tilt/fall/shake), Snow, Icon Shapes (circle/heart/square/custom PNG mask), Sileo Orbit (включая custom PNG), AniTime, Status Clock, Status Bar Colors и Island Glow — с параметрами и диапазонами;
- собственные визуалы через `r_msg2`/RemoteCall;
- сборка `.deb`, установка из встроенного источника/локально, публикация в библиотеку;
- тесты, ограничения, чек-лист перед релизом.

Готовые примеры с manifest и `main.js`: [`DemoTweaks/Sources`](DemoTweaks/Sources). Если нужен только готовый эффект — берите native visual bridge; если нужна своя логика — JavaScript + RemoteCall.

## Что реально работает

- **Kernel R/W** — `KernelRWBridge` вызывает lara-f2 `ds_run()` / `ds_is_ready()` из `Engine/lara/kexploit`, подписанные offset-профили загружаются через `RemoteProfileUpdater`.
- **RemoteCall** — `RemoteCallBridge` создаёт настоящую сессию `RemoteCall(process: "SpringBoard")`, проверяет её вызовом `getpid`, сериализует команды, задаёт таймауты, поддерживает отмену ожидающих команд, idempotency keys и одно ограниченное восстановление.
- **JavaScript-твики** — используются lara `JSTweakEngine` / `JSTweakParams` (JavaScriptCore → RemoteCall). Manifest задаёт `activation`: `persistent` (переключатель, параметры, `on_cleanup`) или `action` (кнопка Run, однократное исполнение и освобождение engine), а также `background`: `restore` или `persist`. Параметры из `config` компилируются и передаются в рантайм.
- **Runtime в меню «человечка»** — нижняя вкладка Runtime и неиспользуемая News удалены; остались четыре вкладки: Featured, Sources, Packages, Search. В меню по аватару на Featured внизу находится только секция **Runtime**: preflight проверяет уже запущенные Kernel R/W/RemoteCall и не повторяет `ds_run`. Сами твики здесь не показываются — включение, выключение, запуск и настройка находятся в карточке пакета во вкладке **Packages**. Dev-пункты остались в **Settings → Sileo-lite**.
- **Lifecycle и kernel panic** — перед respring/terminate и при background выполняются упорядоченный teardown/отсоединение RemoteCall и `ds_fini()`/`ds_suspend_carrier()`. После background carrier восстанавливается через `ds_resume_carrier()`, RemoteCall пересоздаётся, `ds_run()` повторно не запускается. Твики с `background: persist` (визуалы) намеренно оставляют native-эффект в SpringBoard, чтобы его было видно на Home Screen; остальные останавливаются с `on_cleanup`. Неуправляемый synthetic SpringBoard worker/socket carrier больше не остаётся при закрытии приложения.
- **Sources pull-to-refresh** — исправлен краш iOS 27 от private KVC (`value(forKey: "_badge")`): refresh теперь использует только публичные `badgeValue`/`UIRefreshControl`. Дополнительно `RepoManager` больше не падает на дублирующихся package ID: каталог схлопывается по source+package, keep newest version. Проверено реальным refresh-путём на устройстве.
- **Репозитории** — HTTPS-индексы: плоский Debian `Packages` (plain/gzip/bzip2) и подписанный Sileo-lite `index.json` + detached Ed25519 `index.json.sig`. Реальные пакеты парсятся из ответа сервера; кеш индекса доступен офлайн.
- **Пакеты** — метаданные, версии, зависимости/конфликты/Provides, SHA-256, распаковка `.deb` (ar + tar, plain/gzip/bzip2), проверка манифеста, источник, подпись, архитектура и минимальная iOS.
- **Свои `.deb`** — **Settings → Sileo-lite → Import Local .deb…**: файл выбирается в «Файлах» или открывается через AirDrop / «Открыть в Sileo-lite». Также `.deb` можно положить в **Files → On My iPhone → Sileo-lite** — он появится в этом же списке. Локальный файл проходит ту же структурную/манифестную/статическую проверку и mock-песочницу; его SHA-256 вычисляется для транзакции, а устанавливается он той же транзакцией с backup/rollback. Источник у локального файла всегда **Unknown**, установка требует явного подтверждения; Suspicious — отдельного «Install Anyway», Blocked запрещён. Сам `.deb` не скачивается из сети, недостающие зависимости берутся из установленных пакетов или настроенных репозиториев.
- **Визуальные твики** — проверенные native-мосты к реальным эффектам SpringBoard. В репозитории восемь эффектов: **Gravity 2.0.1** (fall/tilt/shake-toggle через Larp CoreMotion/NSInvocation core; 20 Гц, восходящие shake-импульсы от 0.5 g), **Snow 1.0.0** (снег теперь сыплется сверху вниз через всю высоту экрана, а не летит вдоль верхнего края), **Icon Shapes 1.1.0** (circle/heart/square/custom PNG mask; для кастомной маски используется альфа-канал PNG), **Sileo Orbit 1.1.0** (включая custom PNG), **AniTime 1.0.0** (lock-screen character clock), **Status Clock 1.0.0** (формат времени статус-бара, включая секунды), **Status Bar Colors 1.0.0** (цвета Wi‑Fi, сотовой сети, network activity и батареи) и **Island Glow 1.0.0** (цвет, радиус и интенсивность свечения Dynamic Island; требуется Dynamic Island). Sileo Orbit переносит иконку в отдельное SpringBoard-окно и двигает её по экрану через Core Animation; скорость, размер и охват настраиваются. Выбор **PNG** в Change теперь работает нажатием на строку поля: пустое поле открывает PNG-пикер, заполненное — меню замены/сброса. Файл проверяется и нормализуется в прозрачный квадрат 512×512 с сохранением пропорций; размер на экране задаёт только **Icon Size** (40–110 pt). AniTime — анимированные или статичные цифры, секунды, высота 40–200 pt, offset −100…+140 pt и tint. Каждый эффект применяется к реальным элементам SpringBoard, имеет config-параметры, `on_cleanup` и переживает уход приложения в background. Cleanup не теряется, если RemoteCall отсоединён: он запоминается и повторяется после следующего подключения; при выключенном пакете stale-эффект дополнительно снимается force-stop. Исправлена гонка `connect`/`suspend` RemoteCall, из-за которой после быстрого background/foreground cleanup AniTime и Gravity не доходил до SpringBoard. Исходный C-код большинства эффектов — из `Sources/Larp-iOS-main`; Sileo Orbit реализован в Sileo-lite через тот же RemoteCall-мост.
- **Только репозиторий** — IPA больше не содержит `.deb`. Опубликованы **восемь** визуальных твиков: **Gravity 2.0.1**, **Snow 1.0.0**, **Icon Shapes 1.1.0**, **Sileo Orbit 1.1.0**, **AniTime 1.0.0**, **Status Clock 1.0.0**, **Status Bar Colors 1.0.0** и **Island Glow 1.0.0**. Старые one-shot Open Settings/Open Safari, test fixtures Lumen/Aurora и демо **Icon Bounce / Cylinder** убраны из репозитория и исходников; их пакеты, установленные предыдущими сборками, автоматически удаляются при обновлении. Устаревшие действия очереди для исчезнувших пакетов отбрасываются с записью в лог. Исходники, manifest и команды сборки — в [`DemoTweaks`](DemoTweaks/README.md).
- **Встроенная библиотека** — источник **Sileo-lite Library** (`https://hayaralv.github.io/Sileo-lite/repo/`) уже настроен в приложении и обновляется при запуске; по этому адресу есть HTML-страница репозитория. Встроенные кнопки **Install/Update/Delete** и **Update All** применяют действие сразу, без белого Downloads-popup; чужие pending-действия очереди остаются. Confirm в очереди по-прежнему работает для ручных операций. Вкладка **Packages** и категории внутри репозитория показывают все пакеты каталога, включая установленные, без дублирования. При обновлении встроенной библиотеки её unsigned SHA-pin обновляется автоматически; для пользовательских источников смена digest по-прежнему требует проверки. [Сайт](https://hayaralv.github.io/Sileo-lite/) содержит безопасные `.deb`, `library.json` и `repo/Packages`. Welcome-экран получает приветствие и список с сайта; без сети остаётся fallback. Welcome ничего не устанавливает и не запускает kernel. Любой установленный твик с `config` получает кнопку **Change**; `color` редактируется системным color well, а `image` открывает выбор PNG из Files с нормализацией 512×512. Realtime-применение параметров при перетаскивании ползунка пока отложено.
- **Транзакции** — скачивание, проверка, анализ и распаковка в staging до любых изменений; журнал, атомарная замена каталогов, откат и восстановление при следующем запуске.
- **Безопасность** — Esprima AST-анализ JavaScript и отдельная mock-песочница на JavaScriptCore с лимитом шагов. Уровни Verified / Trusted / Unknown / Suspicious / Blocked не выдаются «по имени репозитория».
- **Экраны** — оригинальные Featured, Sources, Installed/Packages, Search, Package Details, Settings и очередь Downloads/попап Sileo. Runtime перенесён в секцию **Runtime** меню по аватару на Featured. Твиками управляют из карточки установленного пакета во вкладке **Packages**: switch включения/выключения для persistent-твика (если Runtime не запущен, приложение предложит его запустить), **Run** для action-твика и **Change** для параметров. В Settings остался раздел `Sileo-lite`: Import Local .deb…, System Console, Logs, Security & Install Policy, Package Queue. В меню пакета — `Sileo-lite: Inspect Security & Sandbox`, `Change Configuration` и `Sileo-lite Options` (конфигурация, отчёт проверки). В About пункт `Developer & Thanks` открывает локальные благодарности без запросов к серверам Sileo. Всё оформлено в таблицах/цветах/иконках оригинального Sileo.
- **Альтернативные иконки** — в том же меню кнопка **Alternate Icons** теперь работает: добавлены 26 официальных вариантов Sileo из исходников и два варианта на основе 1024×1024 ассетов Larp/Terminus, всего 28 переключаемых иконок.
- **Брендинг** — видимые надписи Sileo заменены на Sileo-lite, внутренние имена классов оставлены для совместимости с оригинальным UI.
- **Логи** — категории, уровни, метки времени, поиск, фильтры, детали, экспорт в текст.

## Сборка и проверка

Требуется Xcode 26.6+ и подключённый iPhone на **iOS 27.0–27.2.1** с доверенным сертификатом разработчика. Проверенная конфигурация: iPhone 16 Pro и iPhone 14 Pro (оба на iOS 27.2.1).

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

В проекте только две цели: `Sileo-lite` и `Sileo-liteTests`. Simulator-цель удалена. Поддерживаются все устройства на iOS 27.0–27.2.1; проверка выполнена на физических **iPhone 16 Pro и iPhone 14 Pro (оба на iOS 27.2.1)**. На iPhone 14 Pro (24B156) приложение подписано, установлено и запущено. Обычный прогон: **57 выполнено, 13 opt-in live-тестов пропущено, 44 прошло, 0 падений**; live запускаются флагом `TEST_RUNNER_SILEO_LIVE_TWEAK_DEMO=1`. Полный недеструктивный live-прогон (Safari-тест `testLiveZOpenURLThroughSpringBoard` последним, destructive respring исключён): **56 тестов, 0 падений**. Live-проверены `ds_run`/libkrw, RemoteCall, background cycle с `ds_suspend_carrier`/`ds_resume_carrier`, гонка connect↔suspend, открытие Safari через SpringBoard, Gravity (Tilt & Shake, восстановление через `on_cleanup`), AniTime, Sileo Orbit (включая custom PNG), Snow, Icon Shapes (включая square и custom PNG mask), Status Clock, Status Bar Colors и Island Glow. Отдельные live-тесты подтвердили отложенный cleanup Gravity/AniTime после background, что Gravity и Sileo Orbit переживают RemoteCall suspension, и что новые эффекты снимаются до конца. Destructive respring не запускался. Финальный Debug build 13 (1.0.0) установлен и запущен на iPhone; welcome и каталог обновились до 8 пакетов, Runtime не стартовал. Ранее подтверждены настоящий respring (SpringBoard PID 37→625, teardown до payload) и реальный background через Safari + SIGKILL без новых kernel panic. Локальный импорт тестовых `.deb` и открытие файла через URL подтверждены журналом приложения; отдельно проверено, что Install/Replace локального `.deb` остаётся активным при непустой очереди.

> Важно: приложение не запускает kernel exploit автоматически. Откройте меню по аватару на Featured → **Runtime** → **Verify / Start Runtime** и подтвердите действие. Live-проверка на этом iPhone подтвердила реальный `ds_run()`/libkrw (`selftest rc=0`) и RemoteCall-сессию SpringBoard. Preflight не запускает уже готовые части повторно. Если подходящего подписанного профиля/устройства/сборки нет, состояние честно станет ошибкой; имитации успеха нет. Создание `UIAlertController` из SpringBoard через текущий JS-мост оказалось нестабильным и было удалено из демо; безопасные демо открывают приложения.

## Структура

| Путь | Назначение |
|---|---|
| `Sileo-lite/Core/` | модели, менеджеры репозиториев/пакетов, верификатор, анализатор, песочница, локальный `.deb`-импорт, мосты, рантайм, настройки, диагностика, логи |
| `Sileo-lite/SileoUIKit/UI` | весь оригинальный UIKit UI из `Sources/Sileo/UI` + XIB |
| `Sileo-lite/SileoUIKit/Contrib` | оригинальные UI-хелперы Sileo (Dusk, WhiteBlur и др.) |
| `Sileo-lite/SileoCompat` | адаптеры оригинального UI к ядру Sileo-lite, меню Import/System/Logs/Policy/Options и локальные благодарности |
| `Sileo-lite/SileoCompat/SileoLiteHubViewController.swift` | helper Runtime UI и удаление неиспользуемой News-вкладки; Runtime-строка в меню аватара, управление твиками — в Packages |
| `Sileo-lite/SileoCompat/SileoLiteWelcomeViewController.swift` | welcome-экран с приветствием и каталогом с GitHub Pages |
| `Sileo-lite/App/` | UIKit AppDelegate, оригинальный `Main.storyboard` как корень окна, синхронизация с ядром, приём открытых `.deb` |
| `Sileo-lite/Info.plist` | явный Info.plist: Files sharing, in-place Documents, UTI/тип документа `.deb` |
| `Sileo-lite/LegacyUI_SwiftUI` | прежний собственный SwiftUI-UI; в цель не входит |
| `Sileo-lite/Engine/lara/` | реальные механизмы lara-f2: libkrw/ANE F2, offsets, RemoteCall, VFS/SBX/APFS, JSC-мост, respring |
| `Sileo-lite/EngineSupport/` | компактный адаптер владельца сессии `laramgr` для неизменённого `JSTweakEngine` |
| `Sileo-lite/Sources/` | исходные upstream-деревья, не компилируются в цель |
| `Sileo-lite/Resources/JavaScript/` | Esprima 4.0.1 (BSD-2-Clause) и лицензия |
| `TestFixtures/` | генератор и готовые тестовые `.deb`, подписанный индекс, публичный ключ |
| `DemoTweaks/` | исходники восьми визуальных твиков: Gravity 2.0.1 / Snow 1.0.0 / Icon Shapes 1.1.0 / Sileo Orbit 1.1.0 / AniTime 1.0.0 / Status Clock 1.0.0 / Status Bar Colors 1.0.0 / Island Glow 1.0.0; `.deb` собираются только для публикации в `site/repo/` |
| `Sileo-lite/Sources/Larp-iOS-main/` | upstream-исходники native visual core, перенесённые в target: `NativeTweaks.m`, `Gravity*.h`, `AnimeClock.h` + GIF-ресурсы FlexClock, `HomeSnow.h`, `IconShapes.h`, `TweakLoader.m` и др.; собственный `SileoLiteOrbit.h` добавляет Sileo Orbit |
| `site/` | исходники GitHub Pages-библиотеки; `library.json`, `welcome.json`, `repo/Packages` генерируются `Tools/build_library_site.py` |
| `Sileo-liteTests/` | 44 обычных теста + 13 opt-in live-тестов (один destructive respring) |
| `Docs/ARCHITECTURE.md`, `Docs/TESTING.md` | архитектура, границы и матрица проверок |
| `Docs/TWEAK_AUTHORING.md` | полное руководство разработчика: все способы и возможности твиков, native visual bridge, manifest/config, cleanup, сборка, установка, публикация, тесты |
| `Docs/ROADMAP.md` | что уже работает (восемь визуалов, встроенный repo, Change) и отложенные задачи (in-app JS→deb builder) |
| `Docs/CREDITS.md` | разработчик и полный список использованных проектов и авторов |
| `Docs/RELEASE_NOTES_v1.0.0.md` | предупреждение, состав и известные ограничения v1.0.0 |

## Границы, которые не скрываются

- **Форматы установки.** Установщик — собственный менеджер данных, а не dpkg. `control.tar` читается, но maintainer scripts (`preinst`/`postinst`/`prerm`/`postrm`) не выполняются. Пакеты с явным `SileoLite/manifest.json` поддерживаются для JavaScript, app-local resources и configuration. Native dynamic libraries, SpringBoard extensions и неизвестный runtime отклоняются: загрузка пользовательских dylib/расширений не поддерживается. Встроенные native-визуалы (Gravity/Snow/Icon Shapes/Sileo Orbit/AniTime/Status Clock/Status Bar Colors/Island Glow) — это проверенный C-код в самом приложении, доступный только через фиксированные JS bridge-функции. Сами `.deb` в IPA не входят.
- **Локальный импорт.** Import Local .deb… принимает Sileo-lite-совместимые пакеты (обязателен `SileoLite/manifest.json`). Это не универсальный установщик любых jailbreak-твиков из Cydia/Sileo: MobileSubstrate `.dylib`, SpringBoard extensions и native payload по-прежнему отклоняются. Local-артефакт не имеет подписи репозитория, поэтому его trust намеренно остаётся Unknown даже после успешных проверок. Активная очередь больше не блокирует кнопку Install: локальная установка доступна, если пакет не Blocked и транзакция не выполняется. После успеха удаляются только queue-действия для пакетов, которые изменила эта установка; остальные пункты очереди сохраняются. На устройстве локально установлены Gravity и Sileo Orbit при очереди из четырёх действий; после каждой установки снималось только соответствующее действие, остальные оставались.
- **Где лежат файлы.** Полезная нагрузка распаковывается только в `Application Support/SileoLite`. Системные каталоги через VFS не изменяются. Опасный `dz_zero_system_file_page` намеренно отключён и блокируется анализатором.
- **Сжатие.** Поддерживаются plain, gzip и bzip2. XZ и zstd не реализованы и отклоняются. XZ-декодер был отключён после аварийного завершения теста на физическом устройстве; код не должен вызывать liblzma.
- **Подписи.** Репозиторий может быть Verified только при проверенной Ed25519-подписи индекса закреплённого ключа. HTTPS-индекс без подписи — максимум Trusted (TOFU-пиннинг первого дайджеста). PGP/InRelease и подписи `.deb` не реализованы; это показывается как отсутствие проверенной подписи.
- **Песочница.** Это отдельный JSContext с mocks и только JS-возможностями, без C-моста к RemoteCall/libkrw/VFS/файлам. Она не является отдельным процессом, VM или антивирусом. Лимит шагов кооперативный (инструментированные циклы/функции), память жёстко не ограничена ОС. Score и Kernel Risk — оценки, а не предсказание kernel panic.
- **Live JS-демо.** В проекте проверены реальные `ds_run()`, libkrw selftest, RemoteCall, исполнение JS в SpringBoard, запуск MobileSafari через `UIApplication.openURL:options:completionHandler:`, Gravity (physics + Tilt & Shake), AniTime, Sileo Orbit и его custom PNG, Snow, Icon Shapes (включая square и custom PNG mask), Status Clock, Status Bar Colors и Island Glow. Каждый native-эффект возвращается своим `on_cleanup`, а visual-эффект с `background: persist` переживает RemoteCall suspension. Создание и показ `UIAlertController` из SpringBoard через текущий мост при live-тесте привело к перезапуску SpringBoard, поэтому такое демо удалено. Старые встроенные one-shot демо Open Settings/Open Safari удалены из поставки и репозитория.
- **iOS 27 SDK.** В окружении установлен Xcode 26.6 с SDK iOS 26.5. Deployment target проекта — 26.5. Поддерживаемые устройства — все на iOS 27.0–27.2.1; тесты и live-прогоны выполнены на iPhone 16 Pro и iPhone 14 Pro (оба iOS 27.2.1), физически в этой сессии проверялся iPhone 14 Pro. lara-профили и backend рассчитаны на iOS 27.0–27.2.1; это не делает SDK 26.5 «SDK 27».
- **Respring.** Recommender централизован; автоматического respring нет. Явно подтверждённый respring показывает реальный WebKit payload из `Engine/lara/views/other/respring.swift` только после остановки твиков, `on_cleanup`, destruction RemoteCall и `ds_fini()`. Background-цикл и teardown проверены live; успех самого WebKit payload по-прежнему зависит от SpringBoard и не гарантируется.
- **Совместимость пакетов.** `firmware`/`ios` и `sileo-lite` — виртуальные зависимости; версии сравниваются Debian-совместимым алгоритмом. Установка несовместимого или конфликтующего набора отклоняется до изменений.

## Быстрый сценарий

1. Подключить телефон, собрать и установить `Sileo-lite` (Team уже настроен в `project.yml`).
2. **Sources**: источник **Sileo-lite Library** уже встроен. Можно добавить другие HTTPS-индексы через **+**; для подписанного Sileo-lite JSON также ввести Ed25519 public key.
3. **Search / Packages** → выбрать пакет → меню `More` → `Sileo-lite: Inspect Security & Sandbox` для проверки до установки.
4. Меню по аватару на Featured → **Runtime** → **Verify / Start Runtime** → подтвердить. Preflight переиспользует уже готовые Kernel R/W/RemoteCall и не запускает их повторно.
5. В репозитории нажмите **Install/Update** или **Update All** — действие применится сразу, без попапа. Ручные операции очереди по-прежнему подтверждаются `Confirm`. Установка / обновление / удаление идут одной транзакцией ядра Sileo-lite.
6. Установите визуальный твик из **Sileo-lite Library** (вкладка **Packages** показывает весь каталог) → откройте его в Packages → включите switch в карточке пакета. **Gravity 2.0.1** поддерживает `tilt`/`fall`/`shake`, strength и bounce; **Snow 1.0.0** — density/size/speed/fillScreen и падает сверху вниз; **Icon Shapes 1.1.0** — circle/heart/square/custom PNG mask; **Sileo Orbit 1.1.0** — travel time, icon size, screen coverage и Custom PNG; **AniTime 1.0.0** — animated/static digits, seconds, height, offset и tint (эффект виден на Lock Screen); **Status Clock 1.0.0** — формат времени; **Status Bar Colors 1.0.0** — цвета элементов статус-бара; **Island Glow 1.0.0** — цвет/радиус/интенсивность свечения Dynamic Island. Настройки меняются через **Change**. Для Orbit и Icon Shapes пользовательский PNG нормализуется в 512×512; в Icon Shapes используется альфа-канал выбранной картинки.
7. **Settings → Sileo-lite → Import Local .deb…** → выбрать `.deb` / AirDrop → проверить отчёт → **Install** / **Replace** → подтвердить. Установленные JS-твики открываются во вкладке **Packages**; switch/Run и **Change** находятся в карточке пакета. Для любого установленного пакета с `config` кнопка **Change** открывает параметры; `color` редактируется системным color well.
8. **Settings → Sileo-lite → Logs** для расследования; экспорт логов в файл.

Тестовые материалы и намеренно опасные сценарии находятся в [`TestFixtures/README.md`](TestFixtures/README.md).

Для локальной проверки в корне проекта лежат `LumenCore-1.3.0.deb` и `AuroraAccent-2.1.0.deb`; импортируйте сначала LumenCore, затем AuroraAccent. Как собрать свой пакет с зависимостями в `control` — см. [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md).

## Разработчик и благодарности

Разработчик Sileo-lite — **HayaraLV**. Оригинальный интерфейс принадлежит **Sileo Team** и участникам Sileo; движок — **lara-f2 (Ping-2o)**, **lara (rooootdev)**, **MinePlayer16 / JavaScript-движок** и **Terminus / Revealer Team**; также используются работы **opa334**, **Alfie CG**, **Siguza**, **kolbicz / Cyanide**, **Lumid-Off / Larp-iOS**, **tr3tol / FlexClock**, **yandevelop / AniTime**, **RomashkaTea / Fluidity**, **ryannair05 / Cylinder-Reborn**, **PUC-Rio / Lua** и авторов UI-библиотек. Полный список с ссылками доступен в приложении: **Settings → About → Developer & Thanks → Acknowledgements & Licenses**, а также в [`Docs/CREDITS.md`](Docs/CREDITS.md). Экран благодарностей полностью локальный и не обращается к `sileo-team.json` или другим серверам Sileo.
