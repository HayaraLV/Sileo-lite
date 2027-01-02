<p align="center">
  <img src="site/assets/icon.png" width="132" alt="Sileo-lite">
</p>

<h1 align="center">Sileo-lite</h1>
<p align="center">🌐 <a href="README.md">English</a> · <b>Русский</b></p>

<p align="center"><b>Твой iPhone. Твои правила. Твоя iOS 27.</b></p>
<p align="center">Нативный менеджер твиков, JavaScript-рантайм и настоящий контроль над SpringBoard — в одном приложении.</p>

<p align="center">
  <a href="https://github.com/HayaraLV/Sileo-lite/releases/tag/v2.1.0"><img src="https://img.shields.io/badge/release-v2.1.0-2CB1BE?style=for-the-badge" alt="Release"></a>
  <a href="https://github.com/HayaraLV/Sileo-lite/releases/tag/v2.1.0"><img src="https://img.shields.io/badge/build-58-7C5CFF?style=for-the-badge" alt="Build 58"></a>
  <img src="https://img.shields.io/badge/iOS-27-111827?style=for-the-badge&logo=apple&logoColor=white" alt="iOS 27">
  <img src="https://img.shields.io/badge/tests-136%20passed-22C55E?style=for-the-badge" alt="136 tests passed">
</p>

<p align="center">
  <a href="https://github.com/HayaraLV/Sileo-lite/releases/download/v2.1.0/Sileo-lite-v2.1.0-build58-unsigned.ipa">⬇️ Unsigned IPA</a>
  &nbsp;·&nbsp;
  <a href="https://github.com/HayaraLV/Sileo-lite/releases/download/v2.1.0/Sileo-lite-v2.1.0-build58-unsigned.ipa.sha256">🔐 SHA-256</a>
  &nbsp;·&nbsp;
  <a href="CHANGELOG.md">📖 Changelog</a>
  &nbsp;·&nbsp;
  <a href="Docs/ROADMAP.md">🗺️ Roadmap</a>
</p>

> [!WARNING]
> **Unsigned IPA.** Файл не подписан: для установки используйте свой signing/sideloading workflow. Kernel-функции могут приводить к respring или panic; используйте тестовое устройство и backup. В базовом репозитории **58 пакетов** — 12 визуалов, 45 портов и нативный плагин Cask 3; не каждый проверен отдельно на живом устройстве.

> [!NOTE]
> **2.3.6 (build 66) Tester Build Reborn** — локальная сборка для тестовых устройств. Изменения описаны в [changelog](CHANGELOG.md), но её IPA не приложена к GitHub Release; публичной загрузкой остаётся **2.1.0 (build 58)**. Исторический `sbflush` из build 60 описан в [TESTING](Docs/TESTING.md); в build 66 — **138 тестов** на build 62, 13 opt-in live пропущены, 0 падений; счётчик panic **86** (новый panic относится к **RecPlayJailbreak**). Build 66 установлен на iPhone 14 Pro; Cask 3 включён и проверен на таблице Develop.

## ✨ Что нового в 2.1.0

- **Ultimate Access стал понятнее.** Developer Studio, Premium Library, расширенные инструменты и ранние функции теперь ощущаются как один слой. Его открывают Ultimate и Ultimate Pro; Tester получает полный набор возможностей.
- **Удобный доступ для всех.** У не‑владельцев появилась прямая строка **Import License** в Settings → About. Владелец получил отдельный менеджер доступа, чтобы выдавать, просматривать и отзывать доступ прямо из приложения.
- **Менеджер доступа доведён до конца.** Владелец видит все коды доступа целиком с метками **FREE / USED / REVOKED** и счётчиком активаций, копирует один код касанием, использует **Copy All**, а также отправляет код или отзывает доступ с того же экрана.
- **Новая лента Featured.** Первая вкладка открывается на редакционной подборке 2.1.0: SystemUI, Developer Studio, Premium Library и классические визуалы.
- **Исправление выбора папки включено.** Existing Project… и Import Folder стабильно работают на iOS 27.
- **Проверка.** Signed Debug, unsigned Release и тестовая цель собираются; **136 unit-тестов** на iPhone 14 Pro, 13 opt-in live пропущены, **0 падений**.

## 🧩 Что умеет Sileo-lite

| | Возможность |
|---|---|
| 🧪 | **Kernel R/W + RemoteCall** — реальные вызовы SpringBoard, очистка и безопасный lifecycle. |
| 🧑‍💻 | **Developer Studio** — проекты, файловый браузер, редактор, сборка и автоустановка `.deb`. |
| ✨ | **SystemUI** — Control Center, Dynamic Island, Lock Screen, Dock, Status Bar и Core Animation. |
| 🎨 | **58 готовых пакетов** — 12 визуалов, 45 портов и нативный порт Cask 3 для iOS 27: Gravity, Snow, Cylinder, Cask и другие. |
| 🛡️ | **AppIntegrityGuard** — проверка отладки/инструментации и отзыв платных возможностей при tamper. |
| ⚡ | **Featured** — нативная лента, которую можно обновлять без пересборки приложения. |
| 📦 | **Собственная библиотека** — 58 пакетов, порядок установки и прозрачные ограничения совместимости. |
| 🪄 | **Cask 3** — порт анимаций таблиц Ryan Nair: 16 стилей, длительность и анимация при прокрутке; in-process движок для таблиц Sileo-lite. |
| 💎 | **Ultimate / Ultimate Pro** — дополнительные инструменты, Premium Library и будущие экспериментальные возможности. |

## 📚 Документация

- [🧑‍💻 Гайд по созданию твиков](Docs/TWEAK_AUTHORING.md)
- [🧩 SystemUI API](Docs/SYSTEM_UI_API.md)
- [🧰 Developer Studio](Docs/DEVELOPER_STUDIO.md)
- [🔑 Ultimate Access](Docs/ULTIMATE_ACCESS.md)
- [🧪 Тестирование и ограничения](Docs/TESTING.md)
- [🗺️ Roadmap](Docs/ROADMAP.md)

**Поддержка:** все устройства на **iOS 27.0–27.2.1** (arm64). Build 66 проверен на **iPhone 14 Pro**; iPhone 16 Pro в этом прогоне не тестировался. Публичная библиотека и welcome-сайт: [hayaralv.github.io/Sileo-lite](https://hayaralv.github.io/Sileo-lite/). Базовый репозиторий: **58 пакетов** (12 визуалов + 45 портов + Cask 3); не все портированные твики проверены по отдельности. **Разработчик — HayaraLV.**

## Разработчикам твиков

**Вся справка по созданию твиков — в [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md).** Там описаны все доступные способы и возможности:

- `action` и `persistent` JavaScript-твики, `config`, `on_cleanup` и `background: persist`;
- **фоновый интерактивный оверлей** — `"background": "hold"` удерживает процесс и RemoteCall, пока JS-оверлей нужен на Home Screen/поверх приложений; закрытие вызывает `backgroundHold(false)`. Есть live-проверка build 47, контракт и ограничения — в [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md);
- **Ultimate Access** — открывает Developer Studio, Premium Library и дополнительные инструменты; импорт лицензии — Settings → About → Import License — [`Docs/ULTIMATE_ACCESS.md`](Docs/ULTIMATE_ACCESS.md);
- **Developer Studio (Ultimate / Ultimate Pro)** — локальные проекты, структура файлов, текстовый редактор с проверкой manifest JSON и сборка настоящего `.deb`; подробности и ограничения — [`Docs/DEVELOPER_STUDIO.md`](Docs/DEVELOPER_STUDIO.md);
- все нативные визуальные bridge-функции: Gravity (tilt/fall/shake), Snow, Icon Shapes (circle/heart/square/custom PNG mask), Sileo Orbit (включая custom PNG), AniTime, Status Clock, Status Bar Colors, Island Glow и добавленные в текущую невыпущенную ветку SpringBoard Layout (Dock/сетка/подписи через Cyanide SBCustomizer), экспериментальный iPad-style Floating Dock и MilkyWay Windows (RemoteCall-only окна с drag) — с параметрами и диапазонами;
- **перетаскивание объекта на SpringBoard** — документированный RemoteCall-only путь: MilkyWay создаёт настоящие `UIWindow` с app scene, перетаскивает окно за заголовок и отпускает без инъекции dylib; рецепт, JS-bridge и ограничения — в [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md) и [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md). Это закрытый экспериментальный путь, а не стабильный публичный API;
- целочисленные `config`-поля (`integer`) для счётчиков: дробные значения вроде `5.33`/`6.78` отклоняются проверкой manifest/конфигурации;
- аварийный запуск после обнаруженного сбоя Runtime, явное **Disable All Tweaks / Enable All Tweaks** и немедленное применение выбранного акцента — в текущей невыпущенной ветке после v1.3.0;
- собственные визуалы через `r_msg2`/RemoteCall;
- сборка `.deb`, установка из встроенного источника/локально, публикация в библиотеку;
- тесты, ограничения, чек-лист перед релизом.

Готовые примеры с manifest и `main.js`: [`DemoTweaks/Sources`](DemoTweaks/Sources). Портированные пакеты с исходниками, provenance и ограничениями — [`DemoTweaks/Sources/Ports`](DemoTweaks/Sources/Ports) и [`Docs/PORTED_TWEAKS.md`](Docs/PORTED_TWEAKS.md). Если нужен только готовый эффект — берите native visual bridge; если нужна своя логика — JavaScript + RemoteCall.

## Что реально работает

- **Kernel R/W** — `KernelRWBridge` вызывает lara-f2 `ds_run()` / `ds_is_ready()` из `Engine/lara/kexploit`, подписанные offset-профили загружаются через `RemoteProfileUpdater`.
- **RemoteCall** — `RemoteCallBridge` создаёт настоящую сессию `RemoteCall(process: "SpringBoard")`, проверяет её вызовом `getpid`, сериализует команды, задаёт таймауты, поддерживает отмену ожидающих команд, idempotency keys и одно ограниченное восстановление.
- **JavaScript-твики** — используются lara `JSTweakEngine` / `JSTweakParams` (JavaScriptCore → RemoteCall). Manifest задаёт `activation`: `persistent` (переключатель, параметры, `on_cleanup`) или `action` (кнопка Run, однократное исполнение и освобождение engine), а также `background`: `restore`, `persist` или `hold`. Параметры из `config` компилируются и передаются в рантайм. Для inline-script лент доступны совместимые API `cls`, `views`, `hook`, `always`, `onPrefs`, `onSwitch`, `backgroundHold`, `after`, `every`, `whenGone`, `pref` и `device`; вызовы методов прокси уходят через типизированный NSInvocation-мост RemoteCall.
- **Интерактивный фон (`background: "hold"`)** — для JS-оверлеев, которым нужен drag/кнопки на Home Screen. Именованный audio-hold удерживает процесс Sileo-lite и RemoteCall; при уходе в фон останавливаются только незатронутые твики. Закрытие через `backgroundHold(false)` и выключение пакета снимают owner; при отказе аудио используется обычный безопасный suspend. Live-проверено на build 47: таймеры и координаты продолжали меняться в фоне, возврат в приложение не пересоздавал движок, выключение и JS-релиз подтвердили `RemoteCall suspended for background`. Это не SpringBoard-инъекция. См. [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md).
- **Jinsb/Cyanide-источники** — JSON с `packages[].script`, per-package JSON (`file`) и `tweaks[]`/`scriptURL` принимаются как вход и упаковываются в настоящий `.deb` с manifest и control до проверки/установки; голые URL источников автоматически находят `repo.json`/`stable.json`. Поддерживаются `prefs` kinds `switch`, `slider`, `number`, `integer`, `text`, `color`, `choice`, `note`. Совместимость: `always` — настоящий удалённый class_replaceMethod override (константный YES/NO IMP с turn/restore). Полноценный перехват вызова в `hook`, глобальный `filter` и app injection пока не реализованы — часть скриптов может работать частично. Исходники upstream `Hook/Inject/Pump/Bridge` теперь компилируются отдельной целью `JinsbEngine` с адаптером lara KRW, но библиотека ещё не подключена и не активирована.
- **Портированные твики** — 57 записей из 8 указанных источников сведены в 45 уникальных пакетов, для каждого собран стандартный `.deb` с manifest, config и `supportedBuilds: [">=45"]`. Импорт проверяет опубликованные upstream SHA-256, сохраняет provenance и выполняет синтаксическую проверку Esprima для всех скриптов. Это порты упаковки/метаданных: скрипты с зависимостью от настоящих SpringBoard-хуков, `always` или непрерывной работы в фоне могут работать частично. Полный список — [`Docs/PORTED_TWEAKS.md`](Docs/PORTED_TWEAKS.md).
- **Cylinder 2.0.0 (полный порт Jinsb/ios-cylinder)** — в базовую цель встроены `cylinder.m`, `cylinder_recorder.m`, Lua 5.5.1 и `CylinderScripts.json` (74 записи: 62 Lua-эффекта и 12 include-модулей). Пакет `com.hayaralv.demo.cylinder` даёт **71 эффект** (9 встроенных + 62 Lua), включая Cube, Cylinder, Vortex, Rubik's Cube и Turn; выбор — в **Change**. Движок запекает эффект в Core Animation keyframes и устанавливает их в SpringBoard через `CHRemote`/RemoteCall с `UIUpdateLink`; пользовательский код в SpringBoard не внедряется. Эффект остаётся после ухода приложения в фон и снимается выключением твика или respring. Пакет требует build `>=49`; live-подтверждены Cube и Lua `ViktorX11/Turn`. Остальные 69 эффектов не проверялись по отдельности. Исходники и лицензии — в `Sources/ios-cylinder-main`.
- **MilkyWay Windows (закрытый тест)** — пакет `com.hayaralv.demo.milkyway` открывает до четырёх приложений как настоящие плавающие `UIWindow` SpringBoard. Окно перетаскивается за заголовок, показывает настоящую иконку установленного приложения, сворачивается в pill кнопкой `–`, меняет размер через `SystemUI.milkyway.resize`, получает клавиатурный фокус, закрывается независимо кнопкой `×` и открывается заново через `open(index)`. Реализация RemoteCall-only: без dylib-инъекции, MobileSubstrate-хуков и SPTM. Пока окна активны, беззвучный audio hold не даёт iOS усыпить polling-цикл; подробности и ограничения — [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md). Нужна сборка приложения не ниже build 42.
- **Ultimate Access (закрытый тест)** — открывает Developer Studio, Premium Library и будущие расширенные инструменты; импорт лицензии — в Settings → About. Подробно — [`Docs/ULTIMATE_ACCESS.md`](Docs/ULTIMATE_ACCESS.md).
- **AppIntegrityGuard (build 49)** — при старте выставляется `PT_DENY_ATTACH`, проверяются трассировка, `DYLD_INSERT_LIBRARIES`, XCTest-окружение, загруженные образы и пути frida/substrate/ellekit. При обнаружении подмены отзываются платные Ultimate capabilities (бесплатное управление пакетами остаётся); owner-отладка разрешается `SILEO_ALLOW_DEBUGGER=1`, DEBUG-симуляция — `SILEO_SIMULATE_TAMPER=1`. Это повышение стоимости атаки, **не** абсолютная защита от дампа/декрипта или kernel-level патчинга.
- **Developer Studio (Ultimate / Ultimate Pro)** — проекты твиков в `Application Support/SileoLite/developer-projects`, просмотр структуры, создание файлов, UTF-8 редактор с проверкой `manifest.json` и сборка `.deb` в Documents с автоустановкой в Packages. Собранный пакет устанавливается через локальный импорт; live preview и облачные функции — следующие этапы. Подробно — [`Docs/DEVELOPER_STUDIO.md`](Docs/DEVELOPER_STUDIO.md).
- **Live Sandbox** — 45-секундный изолированный запуск одного твика с автоотключением и фиксацией panic/respring/interrupted. Подробно — [`Docs/SANDBOX.md`](Docs/SANDBOX.md).
- **Сторонние `.dylib` (закрытый тест)** — `NativePluginHost` загружает один schema 2-пакетный `.dylib` через `dlopen` внутри процесса Sileo-lite, с версионируемым C ABI, обязательными `start`/`stop`, логом и app-local config. Это не SpringBoard/SPTM/MobileSubstrate-инъекция; iOS всё ещё проверяет code signing. Плагин после установки выключен, включается только пользователем, не требует RemoteCall и восстанавливается при обычном запуске под failure guard. Контракт и границы — [`Docs/NATIVE_PLUGINS.md`](Docs/NATIVE_PLUGINS.md).
- **Runtime в меню «человечка» и DEV-вкладка** — нижняя вкладка Runtime и неиспользуемая News удалены; базовые вкладки: Featured, Sources, Packages, Search. При capability `developer-studio` (Developer Mode не обязателен с build 50) добавляется отдельная нижняя вкладка **Develop** (молоток) с проектами/редактором/сборкой `.deb`; без capability вкладка скрыта. Вкладка обновляется при старте и по notifications DeveloperMode/Ultimate; старый пункт Developer Studio в **Settings → Sileo-lite** сохранён как второй вход. В меню по аватару на Featured внизу находится только секция **Runtime**: preflight проверяет уже запущенные Kernel R/W/RemoteCall и не повторяет `ds_run`. Сами твики здесь не показываются — включение, выключение, запуск и настройка находятся в карточке пакета во вкладке **Packages**.
- **All Tweaks и акцент** — кнопка **All Off / All On** находится прямо в навигационной панели вкладки **Packages** (и дублируется в Settings → Sileo-lite) с подтверждением; выключение снимает native-эффекты даже без живого JS-движка. Акцент обновляет окно, навигационные панели, кнопки/ячейки и Featured-карточки сразу, без перезапуска; значения слайдеров сохраняются при уходе с экрана и сворачивании.
- **Первый запуск и языки** — welcome-лист показывается один раз после успешного bootstrap (не поверх аварийного alert); в target добавлены 35 языковых ресурсов Sileo с fallback на английский Base.
- **Featured-лента без обновления приложения** — первая вкладка теперь заполняется из `site/featured.json` в main-ветке GitHub: заголовок, баннеры, объявления, карточки репозиториев, избранные твики и кнопки. Приложение тянет JSON по фиксированному URL с cache-busting, хранит последнюю удачную копию в UserDefaults и показывает встроенный fallback, если сети нет. Объявления и ссылки можно менять через GitHub без пересборки IPA; баннеры и иконки лежат в `site/assets`. Классы оригинальных Featured-вью теперь корректно находятся в модуле `Sileo_lite` (раньше lookup искал `Sileo.` и вкладка оставалась пустой). Формат и примеры — в [`site/featured.json`](site/featured.json).
- **Lifecycle и kernel panic** — перед respring/terminate и при background выполняются упорядоченный teardown/отсоединение RemoteCall и `ds_fini()`/`ds_suspend_carrier()`. После background carrier восстанавливается через `ds_resume_carrier()`, RemoteCall пересоздаётся, `ds_run()` повторно не запускается. Твики с `background: persist` (визуалы) намеренно оставляют native-эффект в SpringBoard, чтобы его было видно на Home Screen; остальные останавливаются с `on_cleanup`. Неуправляемый synthetic SpringBoard worker/socket carrier больше не остаётся при закрытии приложения. **Safe Mode build 49:** отчёт показывает последнюю операцию с твиком и отдельный список до 12 недавно активных/затронутых твиков; текст явно предупреждает, что последняя операция — не доказательство причины. Старые записи без списка кандидатов остаются как есть.
- **Sources pull-to-refresh** — исправлен краш iOS 27 от private KVC (`value(forKey: "_badge")`): refresh теперь использует только публичные `badgeValue`/`UIRefreshControl`. Дополнительно `RepoManager` больше не падает на дублирующихся package ID: каталог схлопывается по source+package, keep newest version. Проверено реальным refresh-путём на устройстве.
- **Репозитории** — HTTPS-индексы: плоский Debian `Packages` (plain/gzip/bzip2) и подписанный Sileo-lite `index.json` + detached Ed25519 `index.json.sig`. Реальные пакеты парсятся из ответа сервера; кеш индекса доступен офлайн.
- **Пакеты** — метаданные, версии, зависимости/конфликты/Provides, SHA-256, распаковка `.deb` (ar + tar, plain/gzip/bzip2), проверка манифеста, источник, подпись, архитектура и минимальная iOS.
- **Свои `.deb`** — **Settings → Sileo-lite → Import Local .deb…**: файл выбирается в «Файлах» или открывается через AirDrop / «Открыть в Sileo-lite». Также `.deb` можно положить в **Files → On My iPhone → Sileo-lite** — он появится в этом же списке. Локальный файл проходит ту же структурную/манифестную/статическую проверку и mock-песочницу; его SHA-256 вычисляется для транзакции, а устанавливается он той же транзакцией с backup/rollback. Источник у локального файла всегда **Unknown**, установка требует явного подтверждения; Suspicious — отдельного «Install Anyway», Blocked запрещён. Сам `.deb` не скачивается из сети, недостающие зависимости берутся из установленных пакетов или настроенных репозиториев.
- **Визуальные твики** — проверенные native-мосты к реальным эффектам SpringBoard. В стандартном репозитории текущей ветки двенадцать визуальных твиков: **Gravity 2.0.1** (fall/tilt/shake-toggle через Larp CoreMotion/NSInvocation core; 20 Гц, восходящие shake-импульсы от 0.5 g), **Snow 1.0.0** (снег теперь сыплется сверху вниз через всю высоту экрана, а не летит вдоль верхнего края), **Icon Shapes 1.1.0** (circle/heart/square/custom PNG mask; для кастомной маски используется альфа-канал PNG), **Sileo Orbit 1.1.0** (включая custom PNG), **AniTime 1.0.0** (lock-screen character clock), **Status Clock 1.0.0** (формат времени статус-бара, включая секунды), **Status Bar Colors 1.0.0** (цвета Wi‑Fi, сотовой сети, network activity и батареи) **Island Glow 1.0.0** (цвет, радиус и интенсивность свечения Dynamic Island; требуется Dynamic Island), **SpringBoard Layout 1.0.0** (Dock, сетка и подписи через Cyanide SBCustomizer), экспериментальный **Floating Dock 1.0.0** (iPad-style Dock на iPhone), **MilkyWay Windows 1.0.0** (перетаскиваемые окна приложений) и **Cylinder 2.0.0** (71 эффект перелистывания страниц; полный движок ios-cylinder/Jinsb на Lua 5.5.1, build `>=49`). Sileo Orbit переносит иконку в отдельное SpringBoard-окно и двигает её по экрану через Core Animation; скорость, размер и охват настраиваются. Выбор **PNG** в Change теперь работает нажатием на строку поля: пустое поле открывает PNG-пикер, заполненное — меню замены/сброса. Файл проверяется и нормализуется в прозрачный квадрат 512×512 с сохранением пропорций; размер на экране задаёт только **Icon Size** (40–110 pt). AniTime — анимированные или статичные цифры, секунды, высота 40–200 pt, offset −100…+140 pt и tint. Каждый эффект применяется к реальным элементам SpringBoard, имеет config-параметры, `on_cleanup` и переживает уход приложения в background. Cleanup не теряется, если RemoteCall отсоединён: он запоминается и повторяется после следующего подключения; при выключенном пакете stale-эффект дополнительно снимается force-stop. Исправлена гонка `connect`/`suspend` RemoteCall, из-за которой после быстрого background/foreground cleanup AniTime и Gravity не доходил до SpringBoard. Исходный C-код большинства эффектов — из `Sources/Larp-iOS-main`; Cylinder — из `Sources/ios-cylinder-main` (полный порт Jinsb); Sileo Orbit реализован в Sileo-lite через тот же RemoteCall-мост. MilkyWay использует RemoteCall-only сценовый хостинг и polling заголовка, а не хуки SpringBoard; см. [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md).
- **Очередь как в оригинале** — по умолчанию установка, обновление и Update All из репозитория снова идут через оригинальную очередь Sileo с подтверждением, а не применяются мгновенно. После успешной транзакции свежеустановленные persistent JS-твики включаются автоматически; если Runtime ещё не запущен, enabled-флаг сохраняется и эффект стартует при следующем подключении. Если хотите прежнее поведение с ручным включением, выберите **Settings → Sileo-lite → Tweak Activation → Package card switches**. Переключатели в карточке пакета остаются доступны в обоих режимах.
- **Только репозиторий** — IPA больше не содержит `.deb`. В публичном v1.3.0 (build 34) было опубликовано **13** пакетов: восемь визуалов и пять адаптированных JS-твиков; в текущей ветке эти пять удалены из стандартного репозитория. Публичный gh-pages и локальная пересборка текущей ветки содержат **57** пакетов: **12** визуалов и **45** портов. Cylinder возвращён в build 49 как полноценный порт движка и требует `>=49`; SpringBoard Layout, Floating Dock, MilkyWay и все прежние порты требуют `>=45`. Старые one-shot Open Settings/Open Safari, test fixtures Lumen/Aurora и демо **Icon Bounce** убраны из репозитория и исходников; их пакеты, установленные предыдущими сборками, автоматически удаляются при обновлении. `Cylinder` из этого retired-списка исключён, чтобы новая версия могла обновиться поверх старой. Устаревшие действия очереди для исчезнувших пакетов отбрасываются с записью в лог. Исходники, manifest и команды сборки — в [`DemoTweaks`](DemoTweaks/README.md).
- **Встроенная библиотека** — источник **Sileo-lite Library** (`https://hayaralv.github.io/Sileo-lite/repo/`) уже настроен в приложении и обновляется при запуске; по этому адресу есть HTML-страница репозитория. В режиме `Sileo install queue` (по умолчанию) Install/Update/Replace и Update All идут через оригинальный Downloads-попап с Confirm; в режиме `Package card switches` встроенные кнопки применяют действие сразу, без попапа. Чужие pending-действия очереди остаются в обоих режимах. Вкладка **Packages** и категории внутри репозитория показывают все пакеты каталога, включая установленные, без дублирования. При обновлении встроенной библиотеки её unsigned SHA-pin обновляется автоматически; так же пере-пинятся пользовательские JSON-источники со встроенными inline-скриптами (`packages[].script`, inline-script), потому что их payload целиком находится в индексе. Для остальных пользовательских источников смена digest по-прежнему требует проверки. [Сайт](https://hayaralv.github.io/Sileo-lite/) содержит безопасные `.deb`, `library.json` и `repo/Packages`. Welcome-экран получает приветствие и список с сайта; без сети остаётся fallback. Welcome ничего не устанавливает и не запускает kernel. Любой установленный твик с `config` получает кнопку **Change**; `color` редактируется системным color well, а `image` открывает выбор PNG из Files с нормализацией 512×512. Для JS-твиков с `onPrefs` параметры применяются live при перетаскивании слайдеров; поля без callback сохраняются по **Save**.
- **Транзакции** — скачивание, проверка, анализ и распаковка в staging до любых изменений; журнал, атомарная замена каталогов, откат и восстановление при следующем запуске.
- **Безопасность** — Esprima AST-анализ JavaScript и отдельная mock-песочница на JavaScriptCore с лимитом шагов. Уровни Verified / Trusted / Unknown / Suspicious / Blocked не выдаются «по имени репозитория».
- **Экраны** — оригинальные Featured, Sources, Installed/Packages, Search, Package Details, Settings и очередь Downloads/попап Sileo. Runtime перенесён в секцию **Runtime** меню по аватару на Featured. Твиками управляют из карточки установленного пакета во вкладке **Packages**: switch включения/выключения для persistent-твика (если Runtime не запущен, приложение предложит его запустить), **Run** для action-твика и **Change** для параметров. При capability `developer-studio` (Developer Mode не обязателен с build 50) появляется пятая вкладка **Develop** (проекты, редактор, сборка `.deb`); она вне Settings, но тот же экран остаётся доступен в `Settings → Sileo-lite`. В Settings остался раздел `Sileo-lite`: Import Local .deb…, System Console, Logs, Security & Install Policy, Package Queue. В меню пакета — `Sileo-lite: Inspect Security & Sandbox`, `Change Configuration` и `Sileo-lite Options` (конфигурация, отчёт проверки). В About пункт `Developer & Thanks` открывает локальные благодарности без запросов к серверам Sileo. Всё оформлено в таблицах/цветах/иконках оригинального Sileo.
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
  -allowProvisioningUpdates build-for-testing
```

> [!CAUTION]
> **Не запускайте `xcodebuild test` поверх активного Kernel R/W/RemoteCall или с включёнными твиками.** Установка test runner поверх живой сессии вызывала `sbflush` panic и перезагрузку устройства (в `systemCrashLogs` на 2027-01-01 78 файлов `panic-*`, включая 76 `panic-full`; последний инцидент 15:05, после live-тестов build 47 и RRC 48 новых нет). `build-for-testing` безопасен для компиляции, но не выполняет тесты. Перед реальным test-прогоном выключите все твики и Runtime, дождитесь `RemoteCall suspended for background`, закройте приложение и используйте отдельное чистое устройство/свежую установку. Полный безопасный порядок — в [`Docs/TESTING.md`](Docs/TESTING.md).

В проекте два приложения (`Sileo-lite`, `Sileo-liteClassic`), две статические цели движка Jinsb (`JinsbEngine`, `JinsbAppEngine1`) и тестовый bundle `Sileo-liteTests`; Simulator-цель удалена. Поддерживаются устройства на iOS 27.0–27.2.1. Для **build 66** Release Reborn и Classic собираются; signed Debug build 66 установлен. Cask 3 (Ryan Nair, Apache-2.0) портирован как in-process движок анимаций таблиц со всеми оригинальными стилями; 58-й пакет базового репо его включает. На iPhone 14 Pro движок стартовал (stretch, 0.4 с, animateAlways=true) и анимировал 6 ячеек таблицы Develop (счётчик 116→122), без падений. Cask анимирует только таблицы Sileo-lite/Classic; app/SpringBoard-инъекция ещё не завершена. Последний прогон unit-тестов на устройстве — **138 тестов, 13 opt-in live пропущены, 0 падений** на build 62. Счётчик panic — **86**; новый panic относится к **RecPlayJailbreak**, не к Sileo-lite. iPhone 16 Pro не использовался.

> Важно: приложение не запускает kernel exploit автоматически. Откройте меню по аватару на Featured → **Runtime** → **Verify / Start Runtime** и подтвердите действие. Live-проверка на этом iPhone подтвердила реальный `ds_run()`/libkrw (`selftest rc=0`) и RemoteCall-сессию SpringBoard. Preflight не запускает уже готовые части повторно. Если подходящего подписанного профиля/устройства/сборки нет, состояние честно станет ошибкой; имитации успеха нет. Создание `UIAlertController` из SpringBoard через текущий JS-мост оказалось нестабильным и было удалено из демо; безопасные демо открывают приложения.

## Структура

| Путь | Назначение |
|---|---|
| `Sileo-lite/Core/` | модели, менеджеры репозиториев/пакетов, верификатор, анализатор, песочница, локальный `.deb`-импорт, мосты, рантайм, настройки, диагностика, логи |
| `Sileo-lite/SileoUIKit/UI` | весь оригинальный UIKit UI из `Sources/Sileo/UI` + XIB |
| `Sileo-lite/SileoUIKit/Contrib` | оригинальные UI-хелперы Sileo (Dusk, WhiteBlur и др.) |
| `Sileo-lite/SileoCompat` | адаптеры оригинального UI к ядру Sileo-lite, меню Import/System/Logs/Policy/Options и локальные благодарности |
| `Sileo-lite/SileoCompat/SileoLiteHubViewController.swift` | helper Runtime UI, удаление неиспользуемой News-вкладки и DEV-вкладка Develop (capability developer-studio; Developer Mode не обязателен с build 50); Runtime-строка в меню аватара, управление твиками — в Packages |
| `Sileo-lite/SileoCompat/SileoLiteWelcomeViewController.swift` | welcome-экран с приветствием и каталогом с GitHub Pages |
| `Sileo-lite/App/` | UIKit AppDelegate, оригинальный `Main.storyboard` как корень окна, синхронизация с ядром, приём открытых `.deb` |
| `Sileo-lite/Info.plist` | явный Info.plist: Files sharing, in-place Documents, UTI/тип документа `.deb` |
| `Sileo-lite/LegacyUI_SwiftUI` | прежний собственный SwiftUI-UI; в цель не входит |
| `Sileo-lite/Engine/lara/` | реальные механизмы lara-f2: libkrw/ANE F2, offsets, RemoteCall, VFS/SBX/APFS, JSC-мост, respring |
| `Sileo-lite/EngineSupport/` | компактный адаптер владельца сессии `laramgr` для неизменённого `JSTweakEngine` |
| `Sileo-lite/Sources/` | исходные upstream-деревья, не компилируются в цель |
| `Sileo-lite/Resources/JavaScript/` | Esprima 4.0.1 (BSD-2-Clause) и лицензия |
| `TestFixtures/` | генератор и готовые тестовые `.deb`, подписанный индекс, публичный ключ |
| `DemoTweaks/` | исходники 12 визуалов (Gravity 2.0.1 / Snow 1.0.0 / Icon Shapes 1.1.0 / Sileo Orbit 1.1.0 / AniTime 1.0.0 / Status Clock 1.0.0 / Status Bar Colors 1.0.0 / Island Glow 1.0.0 / SpringBoard Layout 1.0.0 / Floating Dock 1.0.0 / MilkyWay Windows 1.0.0 / Cylinder 2.0.0 — Cylinder требует build `>=49`, SpringBoard Layout/Floating Dock/MilkyWay — `>=45`); пять прежних адаптированных JS-пакетов удалены. Публичный репозиторий содержит 58 пакетов (включая Cask 3). `.deb` собираются для `site/repo/` |
| `Sileo-lite/Sources/Larp-iOS-main/` | upstream-исходники native visual core, перенесённые в target: `NativeTweaks.m`, `Gravity*.h`, `AnimeClock.h` + GIF-ресурсы FlexClock, `HomeSnow.h`, `IconShapes.h`, `TweakLoader.m` и др.; собственный `SileoLiteOrbit.h` добавляет Sileo Orbit |
| `site/` | исходники GitHub Pages-библиотеки; `library.json`, `welcome.json`, `repo/Packages` генерируются `Tools/build_library_site.py` |
| `Sileo-liteTests/` | unit-тесты, включая `FailureGuardTests` и проверки `sileo_sb_layout_*`/`sileo_floating_dock_*`, + 13 opt-in live-тестов (один destructive respring) |
| `Docs/ARCHITECTURE.md`, `Docs/TESTING.md` | архитектура, границы и матрица проверок |
| `Docs/TWEAK_AUTHORING.md` | полное руководство разработчика: все способы и возможности твиков, native visual bridge, manifest/config, cleanup, сборка, установка, публикация, тесты |
| [`Sileo_deb_Porter_Ultra.py`](Sileo_deb_Porter_Ultra.py), [`Docs/PORTER_ULTRA.md`](Docs/PORTER_ULTRA.md) | одна ссылка репозитория → рейтинг тяжёлых твиков → JS-порт → `.deb` для Sileo-lite; native-бинарь только анализируется, без поддельного `.deb` |
| `Docs/NATIVE_PLUGINS.md` | native plugin ABI 1: manifest, C-контракт, code signing, лимиты и задел под будущую SpringBoard/SPTM-инъекцию |
| `Docs/TWEAK_AUTHORING.md` | также описывает MilkyWay Windows и интерактивные фоновые оверлеи (`background: "hold"`) |
| [`Docs/CLASSIC_UI.md`](Docs/CLASSIC_UI.md) | Classic Sileo UI как companion-приложение, переключение с Reborn и общий Plan |
| `Docs/ULTIMATE_ACCESS.md` | что открывает Ultimate Access и как его активировать |
| `Docs/DEVELOPER_STUDIO.md` | Ultimate / Ultimate Pro: проекты, импорт папок и сборка `.deb` |
| `Docs/SANDBOX.md` | live-песочница: запуск, критерии результата и ограничения |
| `Docs/PORTED_TWEAKS.md` | 45 портированных Jinsb/Cyanide-пакетов, источники, config и ограничения совместимости |
| `Examples/NativePlugin/` | минимальный сторонний `.dylib` и Makefile для проверки ABI 1 |
| `Docs/ROADMAP.md` | публичный релиз v1.3.0, текущая ветка 2.1.0 (публичная библиотека из 57 пакетов), ожидания v2.1.0 и отложенные задачи |
| [`CHANGELOG.md`](CHANGELOG.md) | изменения, проверка и известные ограничения v2.1.0 Ultimate |
| `Docs/CREDITS.md` | разработчик и полный список использованных проектов и авторов |

## Границы, которые не скрываются

- **Форматы установки.** Установщик — собственный менеджер данных, а не dpkg. `control.tar` читается, но maintainer scripts (`preinst`/`postinst`/`prerm`/`postrm`) не выполняются. Пакеты с явным `SileoLite/manifest.json` поддерживаются для JavaScript, app-local resources, configuration и experimental in-process native plugins. `native-library` допустим только как schema 2 `native_plugin` с ABI 1; SpringBoard extensions, fat dylibs и неизвестный runtime отклоняются. `.dylib` не инжектится в SpringBoard, code signing не обходится, SPTM не используется. Встроенные native-визуалы (Gravity/Snow/Icon Shapes/Sileo Orbit/AniTime/Status Clock/Status Bar Colors/Island Glow) — это проверенный C-код в самом приложении, доступный только через фиксированные JS bridge-функции. Сами `.deb` в IPA не входят.
- **Локальный импорт.** Import Local .deb… принимает Sileo-lite-совместимые пакеты (обязателен `SileoLite/manifest.json`). Это не универсальный установщик любых jailbreak-твиков из Cydia/Sileo: MobileSubstrate `.dylib`, SpringBoard extensions и native payload без ABI 1 по-прежнему отклоняются. In-process native plugin можно импортировать локально, но он получает Suspicious из-за `native.unreviewed` и требует отдельного подтверждения. Local-артефакт не имеет подписи репозитория, поэтому его trust намеренно остаётся Unknown даже после успешных проверок. Активная очередь больше не блокирует кнопку Install: локальная установка доступна, если пакет не Blocked и транзакция не выполняется. После успеха удаляются только queue-действия для пакетов, которые изменила эта установка; остальные пункты очереди сохраняются. На устройстве локально установлены Gravity и Sileo Orbit при очереди из четырёх действий; после каждой установки снималось только соответствующее действие, остальные оставались.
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
5. В репозитории нажмите **Install/Update** или **Update All** — по умолчанию действие попадёт в оригинальную очередь и применится после `Confirm` в Downloads-попапе. Для мгновенного применения выберите `Package card switches` в **Settings → Sileo-lite → Tweak Activation**. Установка / обновление / удаление идут одной транзакцией ядра Sileo-lite.
6. Установите визуальный твик из **Sileo-lite Library** (вкладка **Packages** показывает весь каталог). По умолчанию свежеустановленный persistent-твик включится автоматически после транзакции (при готовом Runtime; иначе enabled-флаг дождётся следующего подключения). Ручной switch в карточке пакета остаётся доступным в обоих режимах. **Gravity 2.0.1** поддерживает `tilt`/`fall`/`shake`, strength и bounce; **Snow 1.0.0** — density/size/speed/fillScreen и падает сверху вниз; **Icon Shapes 1.1.0** — circle/heart/square/custom PNG mask; **Sileo Orbit 1.1.0** — travel time, icon size, screen coverage и Custom PNG; **AniTime 1.0.0** — animated/static digits, seconds, height, offset и tint (эффект виден на Lock Screen); **Status Clock 1.0.0** — формат времени; **Status Bar Colors 1.0.0** — цвета элементов статус-бара; **Island Glow 1.0.0** — цвет/радиус/интенсивность свечения Dynamic Island. Настройки меняются через **Change**. Для Orbit и Icon Shapes пользовательский PNG нормализуется в 512×512; в Icon Shapes используется альфа-канал выбранной картинки.
7. **Settings → Sileo-lite → Import Local .deb…** → выбрать `.deb` / AirDrop → проверить отчёт → **Install** / **Replace** → подтвердить. Установленные JS-твики открываются во вкладке **Packages**; switch/Run и **Change** находятся в карточке пакета. Для любого установленного пакета с `config` кнопка **Change** открывает параметры; `color` редактируется системным color well.
8. **Settings → Sileo-lite → Logs** для расследования; экспорт логов в файл.

Тестовые материалы и намеренно опасные сценарии находятся в [`TestFixtures/README.md`](TestFixtures/README.md).

Для локальной проверки в корне проекта лежат `LumenCore-1.3.0.deb` и `AuroraAccent-2.1.0.deb`; импортируйте сначала LumenCore, затем AuroraAccent. Как собрать свой пакет с зависимостями в `control` — см. [`Docs/TWEAK_AUTHORING.md`](Docs/TWEAK_AUTHORING.md).

## Разработчик и благодарности

Разработчик Sileo-lite — **HayaraLV**. Оригинальный интерфейс принадлежит **Sileo Team** и участникам Sileo; движок — **lara-f2 (Ping-2o)**, **lara (rooootdev)**, **MinePlayer16 / JavaScript-движок** и **Terminus / Revealer Team**; также используются работы **opa334**, **Alfie CG**, **Siguza**, **kolbicz / Cyanide**, **Lumid-Off / Larp-iOS**, **tr3tol / FlexClock**, **yandevelop / AniTime**, **RomashkaTea / Fluidity**, **ryannair05 / Cylinder-Reborn**, **PUC-Rio / Lua** и авторов UI-библиотек. Полный список с ссылками доступен в приложении: **Settings → About → Developer & Thanks → Acknowledgements & Licenses**, а также в [`Docs/CREDITS.md`](Docs/CREDITS.md). Экран благодарностей полностью локальный и не обращается к `sileo-team.json` или другим серверам Sileo.
