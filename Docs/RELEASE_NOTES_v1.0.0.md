# Sileo-lite v1.0.0 (build 15) — stable release

> **Unsigned IPA и kernel-функции.** Приложенный IPA не подписан и не устанавливается обычным способом на заблокированный iPhone. Kernel R/W, RemoteCall и JS-твики могут перезапустить SpringBoard, вызвать kernel panic или потерю данных. v1.0.0 — stable-релиз для протестированных сценариев, но известные ограничения lara (включая риск `sbflush` при forceful kill с активным RemoteCall и watchdog-инцидент неверно упорядоченного live-прогона) сохраняются. Используйте тестовое устройство и backup.

**Поддержка:** все устройства на **iOS 27.0–27.2.1**. Протестировано на **iPhone 16 Pro и iPhone 14 Pro (оба на iOS 27.2.1)**.

## Изменения в build 15

- **Первая вкладка Featured исправлена.** Причина пустоты была двойной: приложение тянуло оригинальный внешний `featured-*.json` с `getsileo.app`, а динамический поиск классов искал `Sileo.Featured…`, хотя текущий модуль называется `Sileo_lite`. Теперь lookup идёт по актуальному модулю с fallback на `Sileo`, а также исправлен `DepictionBaseView` для обычных depiction-вью.
- **Исправлено падение при старте ленты.** Первый тестовый запуск build 15 упал в `FeaturedBaseView.view`: `UINavigationBar.appearance().tintColor` оказался `nil` до полного применения темы, а код делал force-unwrap. Добавлен fallback `UIColor.tintColor` в `FeaturedBaseView` и `DepictionBaseView`; после этого лента рендерится.
- **Содержимое Featured меняется без обновления приложения.** Вкладка загружает `site/featured.json` из main-ветки через фиксированный raw-URL с cache-busting. Последний удачный JSON кешируется в UserDefaults, при отсутствии сети показывается встроенный fallback. Внешние canister-запросы из Feature-экрана удалены.
- **В ленте есть объявления и репозитории.** Добавлен нативный класс `FeaturedAnnouncementsView`: карточки с заголовком, текстом и кнопкой; действия `openSources`, `openPackages`, `https://…`, `mailto:`. В стартовом `featured.json` — три баннера, два объявления, две карточки репозиториев, три избранных твика и ссылка на библиотеку. Новые баннеры/иконки лежат в `site/assets/featured-*.png`.
- **Как менять контент.** Отредактируйте `site/featured.json` в main-ветке GitHub (и при необходимости добавьте картинки в `site/assets`). Пересобирать IPA или публиковать сайт заново не нужно. Формат и примеры — в [`Docs/FEATURED.md`](FEATURED.md).
- **Проверка.** Release build 15 пересобран после tint-фикса, IPA проверен `unzip -t`; тестовый таргет собран. Debug build 15 установлен и запущен на физическом iPhone 14 Pro: в логе дважды `Featured feed rendered :: remote=yes`, новых crash/panic нет. Обычный набор build 14 остаётся 58 выполнено / 13 live пропущено / 45 прошло; новый тест Featured добавлен в таргет, но не запускался. `panic-full` — 61.

## Изменения в build 14

- **Установка через оригинальную очередь Sileo.** В новом режиме по умолчанию кнопки Install/Update/Replace из репозитория и Update All больше не применяют пакеты мгновенно: действие попадает в оригинальную очередь и ждёт Confirm в Downloads-попапе. Это работает для всех пакетов репозитория, а не только для визуалов.
- **Твики включаются вместе с установкой.** После успешной транзакции очереди свежеустановленные persistent JavaScript-твики автоматически получают enabled-флаг и запускаются, если Kernel R/W + RemoteCall уже готовы. Если Runtime ещё не подключён, флаг сохраняется, а существующий путь восстановления запустит твики при следующем успешном подключении. Обновление/reinstall не сбрасывает уже выбранное пользователем состояние; one-shot action-твики по-прежнему запускаются кнопкой Run.
- **Выбор режима в настройках.** **Settings → Sileo-lite → Tweak Activation** предлагает:
  - **Sileo install queue** (по умолчанию) — оригинальная очередь и авто-активация после установки;
  - **Package card switches** — прежнее мгновенное применение и ручное включение переключателями.
  Ручные переключатели в карточке пакета и в Settings сохранены в обоих режимах, поэтому твик можно выключить/включить без удаления.
- **Совместимость настроек.** Новое поле `tweakActivationPolicy` опционально: старые сохранённые настройки без него декодируются и получают режим очереди. Добавлен unit-тест миграции `testTweakActivationSettingMigratesAndDefaultsToQueue`.
- **Проверка.** Обычный прогон изменённого кода (Debug build 13 перед bump версии): `TEST SUCCEEDED`, **58 выполнено, 13 live пропущено, 45 прошло, 0 падений**. Release build 14 собран; Debug build 14 установлен и запущен на iPhone. Queue-путь проверен компиляцией, логикой `AppModel`/`DownloadManager` и unit-тестом настройки; UI-подтверждение оригинального попапа и auto-enable на устройстве вручную не снимались. Повторная тестовая установка поверх активного RemoteCall дала `sbflush` panic (счётчик 61), поэтому финальный test-прогон build 14 не выполнялся. Kernel/RemoteCall-код не менялся.

## Изменения в build 13

- **Исправлено выключение Gravity и AniTime.** В логах подтверждена гонка `RemoteCall.connect()` с `suspendForBackground()`: при быстром background/foreground сессия падала с `Session initialization failed`, все reconnect-попытки не проходили, и cleanup эффекта не доходил до SpringBoard. Теперь background-цикл помечается с самого начала, ожидает уже идущую инициализацию (до 10 с), не допускает новый `connect()` во время приостановки, а возобновление дожидается завершения suspend. Cleanup Snow, Icon Shapes, Gravity, AniTime и трёх новых твиков запоминается при отсоединённом RemoteCall, повторяется после reconnect и дополнительно force-stop выполняется для уже выключенного пакета. Live-тесты подтвердили отложенный cleanup Gravity/AniTime после background и успешное переподключение после гонки connect↔suspend.
- **Orbit: выбор PNG теперь кликабелен.** Строка `image`-поля в Change больше не зависит от неработавшей кнопки-меню: пустое поле открывает PNG-пикер по нажатию, заполненное показывает меню «Change PNG… / Use Built-in / Cancel». Для iPad меню привязано к source view. Нормализация PNG в прозрачный квадрат 512×512 сохранена; сброс на встроенную иконку работает.
- **Snow летит сверху вниз.** `emissionLongitude` исправлен с `π/2` (вдоль верхнего края) на `π` (вниз по экрану); тест SnowAppearance обновлён. Снег по-прежнему можно включить на весь экран.
- **Icon Shapes 1.1.0: квадрат и своя форма.** Добавлены `square` и `custom`: для custom выбирается PNG, из которого берётся альфа-канал как маска; оригинальные иконки/подписи не заменяются, cleanup восстанавливает слои. Live-тест подтвердил square и custom-маску. Старый тройной drop остаётся в native-коде, но убран из picker.
- **Новые визуалы.** **Status Clock 1.0.0** настраивает формат времени статус-бара (по умолчанию `HH:mm:ss`); **Status Bar Colors 1.0.0** меняет цвета Wi‑Fi, сотовой сети, network activity и батареи; **Island Glow 1.0.0** добавляет Dynamic Island свечение с цветом, радиусом 1–40 pt, прозрачностью 0–1 и фиксацией при смене формы. Все три — `persistent` + `background: persist`, с `config`, `on_cleanup` и отложенным cleanup; live-тест применил и снял каждый. Island Glow требует Dynamic Island.
- **Убраны демо Icon Bounce и Cylinder.** Их исходники удалены из `DemoTweaks/Sources`, список сборки и сайта; пакеты, установленные старыми сборками, добавлены в авто-удаляемые retired. One-shot Open Settings/Open Safari и fixtures Lumen/Aurora также остаются удалёнными. В публичной библиотеке теперь **восемь** визуалов: Gravity 2.0.1, Snow 1.0.0, Icon Shapes 1.1.0, Sileo Orbit 1.1.0, AniTime 1.0.0, Status Clock 1.0.0, Status Bar Colors 1.0.0 и Island Glow 1.0.0.
- **Поддержка и документация.** Заявлены все устройства на iOS 27.0–27.2.1 и проверка на iPhone 16 Pro / iPhone 14 Pro (оба iOS 27.2.1); обновлены README, руководство разработчика, архитектура, roadmap, testing, DemoTweaks README, welcome fallback, сайт и GitHub Pages. В приложении и на сайте показывается один и тот же список восьми эффектов.
- **Проверка.** Обычный прогон: `TEST SUCCEEDED`, **57 выполнено, 13 live пропущено, 44 прошло, 0 падений**. Полный недеструктивный live-прогон (56 тестов, Safari-тест последним, destructive respring исключён): **0 падений**. Отдельно прошли live-тесты отложенного cleanup, гонки connect↔suspend, трёх новых твиков и квадратной/custom-маски. `panic-full` — **60**, новых нет. Debug build 13 (1.0.0) установлен и запущен на iPhone; каталог и welcome обновлены до 8 пакетов, Runtime не стартовал.
- **IPA пересобран после сообщения о повреждённом файле.** Release build 13 заново собран с нуля, IPA упакован заново без extended attributes и проверен `unzip -t`, распаковкой macOS `ditto -x -k`, `plutil -lint`, подсчётом 28 alternate icons / 22 FlexClock GIF / 0 `.deb`; исполняемый файл — arm64. Код и версия не менялись (1.0.0, build 13). Новый SHA-256 — `389c7fedf905d727001ea389b6e2e735c201ec70d2b7123cf71ec7249673c7fb`.

## Что вошло в v1.0.0

- **Sileo Orbit 1.1.0: пользовательский PNG.** В карточке Orbit → **Change → Custom PNG → Choose PNG…** можно выбрать собственный PNG из Files. Файл проверяется как PNG, уменьшается и вписывается с сохранением пропорций в прозрачный квадрат 512×512 (`SileoImageStorage`). Поэтому исходные пиксели и соотношение сторон больше не влияют на размер иконки на экране: отображаемый размер задаёт только встроенный параметр **Icon Size** (40–110 pt). Вернуть стандартную иконку Sileo можно пунктом **Use Built-in Icon**. В manifest появился новый тип config-поля `image`.
- **AniTime 1.0.0 из Larp.** Реализован lock-screen character clock на базе Larp `AnimeClock.h` и GIF-набора FlexClock: анимированные или статичные цифры, секунды, высота 40–200 pt, вертикальное смещение −100…+140 pt, необязательный tint. Доступны `sileo_anitime_apply` / `sileo_anitime_stop`, `on_cleanup`, отложенный cleanup после потери RemoteCall и force-stop stale-эффекта при выключенном пакете. В приложение встроены 22 оригинальных GIF-цифры FlexClock и notice.
- **В build 12 в repo было семь твиков:** Gravity 2.0.1, Snow 1.0.0, Icon Shapes 1.0.0, Icon Bounce 1.0.0, Cylinder 1.0.0, Sileo Orbit 1.1.0 и AniTime 1.0.0. Финальный build 13 заменяет этот набор восемью эффектами (см. выше). IPA по-прежнему не содержит встроенных `.deb`.
- **Стабильность и проверка build 12.** Обычный прогон: `TEST SUCCEEDED`, **53 выполнено, 9 live пропущено, 44 прошло, 0 падений**. Полный недеструктивный live-прогон (без destructive respring) прошёл после перестановки Safari-теста последним: **52 теста, 0 падений**. Проверены SpringBoard bindings, OpenURL, background/foreground cycle, Gravity, AniTime, Orbit с custom PNG и со стандартной иконкой, Snow, Icon Shapes, Icon Bounce, Cylinder и сохранение эффектов при RemoteCall suspension. Destructive respring-тест не запускался. `panic-full` — 60: два старых `sbflush` и один `watchdog timeout` в live-прогоне, где Safari-тест оставил тестовый хост в фоне; после перестановки Safari-теста последним новых panic нет. Snow/Icon Shapes/Icon Bounce/Cylinder один раз получил временные таймауты `libkrw` и прошёл при повторе. Debug build 12 (1.0.0) был установлен и запущен на iPhone для исторической проверки; финальный build 13 заменил его.

## Изменения в build 11

- **Gravity снова выключается после возврата из Home Screen.** В логе устройства выключение Gravity падало с `sileo_gravity_stop -> failed: RemoteCall session is not ready`: фон сохраняет эффект в SpringBoard, а RemoteCall к этому моменту уже отсоединён. Теперь запрос на удаление запоминается (`pendingGravityStop`), `TweakRuntimeManager.stop` ждёт текущую инициализацию и делает до шести попыток reconnect, а `AppModel.connectRemote` повторяет отложенный cleanup. Если пакет Gravity уже выключен, при следующем подключении stale-эффект дополнительно снимается force-stop.
- **Встряхивание Gravity теперь видно.** Tilt/shake-путь переведён с 10 Гц и порога 0.8 g на 20 Гц и 0.5 g. В обычном tilt-режиме shake-импульс раньше был направлен вниз — после оседания иконок у нижней границы он не давал видимого движения; теперь импульс направлен вверх и имеет magnitude 1.5. Shake-toggle использует тот же порог и более частые сэмплы. Физическое встряхивание автоматизировать нельзя; проверены сборка, unit-тесты и установка.
- **Gravity 2.0.1 опубликован в репозитории.** Manifest и `.deb` подняты до 2.0.1, `site/library.json`, `site/repo/Packages`, `site/repo/debs/` и gh-pages обновлены. Для native-исправлений нужно обновить приложение до build 11, затем обновить Gravity из репозитория.
- **Проверка.** `TEST SUCCEEDED`, **49 выполнено, 7 live пропущено, 42 прошло, 0 падений**. Debug build 11 установлен и запущен на iPhone; Runtime не запускался. `panic-full` — 59, новых нет. Live-проверка встряхивания руками и сценария «background → reconnect → disable» остаётся ручной.

## Изменения в build 10

- **Твиками управляют из Packages.** В карточке установленного JS-твика во вкладке **Packages** появился switch включения/выключения для persistent-твика. Если Kernel R/W или RemoteCall ещё не готовы, switch предлагает запустить Runtime через идемпотентный preflight и только затем включает твик. Для action-твиков в карточке есть **Run**, для параметров — **Change**. Во время транзакции и операции Runtime контролы блокируются; ошибки показываются alert-ом.
- **Меню «человечка» исправлено.** Секция профиля теперь называется **Runtime** и содержит только одну строку — проверку/запуск Kernel R/W + RemoteCall. Список твиков из меню убран (он ломал вёрстку), поэтому меню осталось компактным; твики по-прежнему доступны в карточках пакетов в **Packages**. Footer секции прямо указывает, где включать и настраивать твики.
- **README явно указывает инструкцию по созданию твиков.** Ссылка на [`TWEAK_AUTHORING.md`](TWEAK_AUTHORING.md) вынесена отдельной строкой в начало README и продублирована в разделе «Разработчикам твиков»; README, руководство, архитектура, roadmap, testing и сайт обновлены под новый путь управления твиками.
- **Дополнительный аудит стабильности.** Повторно проверены lifecycle-пути respring/terminate/background, запуск Runtime и обработка RemoteCall. Новых небезопасных путей не найдено; исправления build 9 (идемпотентный suspend, ранний suspend на `willResignActive`, preflight без повторного `ds_run`, retry connect, устранение stack overflow) сохранены. Build 10 установлен на iPhone и запущен с вкладкой Packages: 6 пакетов каталога, Sileo Orbit установлен и выключен, очередь пуста, Runtime не запускался. Новых `panic-full` нет; общий счётчик остаётся 59.

## Изменения в build 9

- **Runtime перенесён в скрытое меню «человечка» на Featured.** Нижняя вкладка Runtime и неиспользуемая News удалены; вкладок теперь четыре. Внизу меню профиля появилась читаемая секция **Tweaks & Runtime** с preflight Runtime, списком JS-твиков, switch/Run и переходом к настройке.
- **Preflight Runtime без повторного запуска.** `ensureRuntimeReady` переиспользует уже готовые Kernel R/W и RemoteCall, ждёт выполняющуюся инициализацию и не запускает второй `ds_run`. Второй вызов на устройстве подтвердил: `first=true second=true`, в логе `Runtime already ready; skipping startup`.
- **Стабильность RemoteCall.** Устранена повторная приостановка carrier при дублирующихся background/inactive событиях (она приводила к `Session initialization failed`), добавлены идемпотентные guards, повторные попытки connect и очистка Orbit после reconnect. Дополнительно suspend выполняется уже на `willResignActive`, чтобы app-switcher force-quit успевал отцепить RemoteCall до SIGKILL.
- **Удаление свайпом работает.** `DownloadManager.add(.uninstallations)` теперь сразу применяет `.remove` через тот же встроенный путь без popup. На устройстве все 6 накопившихся remove-действий применились одной транзакцией; installed и queue стали пустыми.
- **Исправлен stack-overflow краш.** `Repo.reloadInstalled` больше не вызывает `PackageListManager.installedPackages` во время построения `Repo` (это давало бесконечную рекурсию `RepoManager.repoList → Repo.init → installedPackages → repoList`).
- **Альтернативные иконки работают.** Добавлены 26 официальных вариантов Sileo из исходников и 2 варианта из 1024×1024 ассетов Larp и Terminus (всего 28). На устройстве выбор `OG` и возврат на `stock` прошли с `error=none`.
- **Realtime-изменение параметров ползунков** и **картинки, парсящиеся из repo**, не реализованы; записаны в roadmap. Анимационный «всплеск» при включении твика также оставлен в roadmap.

## Исправления в build 8

- **Встроенные кнопки репозитория снова обновляют и ставят твики.** Install/Update/Replace и Update All теперь применяют действие сразу через `AppModel.applyBuiltInQueueActions`, не отправляя пользователя в белый Downloads-popup. Update All выполняет только update-действия; pending install-действия остаются.
- **Репозиторий показывает установленные пакеты.** Категории источника больше не скрывают installed-пакеты: на устройстве `repository category count :: Tweaks=6`, включая установленный Orbit.
- **Orbit отключается даже после потери RemoteCall.** Перед `on_cleanup` runtime переподключает RemoteCall; если это не удалось, cleanup запоминается и выполняется после следующего соединения. При connect с выключенным/удалённым Orbit старый overlay принудительно снимается.
- **Realtime-применение параметров** при перетаскивании ползунков пока не реализовано; добавлено в roadmap как отложенное.

Проверено на iPhone: `Update All` обновил Gravity 1.0.0 → 2.0.0 (`Package transaction completed`); репозиторные install-кнопки установили Icon Bounce, затем Cylinder, Icon Shapes и Snow; категория репозитория Tweaks показывает 6; при подключении с выключенным Orbit лог показал `Sileo Orbit cleanup checked :: disabled`. Обычный прогон: `TEST SUCCEEDED`, **49 выполнено, 7 live пропущено, 42 прошло**.

## Исправление в build 7

- **Install/Replace локального `.deb` больше не серая из-за активной очереди.** Раньше `SileoLocalPackageReviewController` отключал кнопку при любом непустом `AppModel.shared.queue`. Теперь локальный импорт блокируют только `Blocked`-пакет и реально идущая транзакция.
- **Очередь при этом не теряется.** После успешной локальной установки AppModel удаляет только queue-действия для пакетов, которые изменились в этой транзакции (включая установленные зависимости). Несвязанные pending-действия остаются. Если в очереди был install/update/reinstall/remove того же пакета, локальная установка его заменяет и это явно написано в review и alert.
- **Проверено на iPhone при непустой очереди.** build 7 открыл локальный review `DemoGravity-1.0.0.deb` при `queue=4`; лог: `Local review install button :: title=Replace enabled=true queue=4 applying=false trust=Unknown`. Затем реально установлены локальные `DemoGravity-1.0.0.deb` (Replace) и `DemoSileoOrbit-1.0.0.deb` при той же очереди: `Package transaction completed`, `Local install superseded queued actions`; очередь уменьшилась 4→3→2. Исчезли только `remove gravity` и `install sileoorbit`, а `install iconbounce` и `install iconshapes` остались. После установки Sileo Orbit включился и применился: `Tweak enabled: Sileo-lite Visual: Sileo Orbit`, `sileo_icon_orbit_apply -> ok: Sileo Orbit applied...`.
- **Тест регрессии:** policy-тест проверяет, что Unknown-пакет можно установить при очереди, Blocked/идущая транзакция по-прежнему блокируют, а фильтр queue-действий удаляет только совпавшие package ID.

Build 7 включает все изменения build 6.

## Главное в build 6

- **Собственный визуал Sileo Orbit.** Настоящая иконка Sileo из app bundle передаётся в SpringBoard как PNG, размещается в отдельном неинтерактивном `UIWindow` и движется по экрану двумя `CABasicAnimation` с разными периодами. Настройки: travel time 2–12 с, размер 40–110 pt, охват 0,30–1,0. Эффект зарегистрирован как `persistent` + `background: persist`, переживает RemoteCall suspension и снимается через `on_cleanup`.
- **Только репозиторий, без встроенных `.deb`.** IPA больше не содержит demo-пакетов. В публичной библиотеке остались шесть визуалов: Gravity 2.0.0, Snow, Icon Shapes, Icon Bounce, Cylinder и Sileo Orbit 1.0.0.
- **Старые тестовые твики убраны.** One-shot Open Settings/Open Safari и test fixtures LumenCore/AuroraAccent исключены из источников и сайта. Если предыдущая сборка их установила, Sileo-lite при запуске удаляет эти известные пакеты как retired test packages. Устаревшие queue-действия для исчезнувших пакетов отбрасываются с записью в лог.
- **Packages снова «видит» репозиторий.** Оригинальный storyboard жёстко ставил вкладке Packages идентификатор `--installed`, поэтому новые пакеты каталога были видны только через Search. Теперь Packages загружает весь каталог (и установленные пакеты без дублирования). На устройстве лог подтвердил `Package list loaded :: identifier= count=6`.
- **Встроенная библиотека обновляется без вечного pin-конфликта.** При публикации нового unsigned индекса встроенный источник пере-пинит SHA-256. Раньше он оставался с `indexChangedSincePin` и ошибкой, хотя каталог уже обновился. Пользовательские источники по-прежнему получают предупреждение при смене digest без подписи.
- **Сборка библиотеки из исходников.** `Tools/build_library_site.py` теперь сам собирает каждый `.deb` из `DemoTweaks/Sources` во временный каталог, проверяет manifest/control, публикует `site/library` и `site/repo/debs`, обновляет `library.json`, `Packages` и список пакетов на странице `/repo/`. Каталог `DemoTweaks/Packages` удалён из проекта и больше не попадает в ресурсы IPA.
- **Репозиторий и установка из build 5 сохранены.** `/repo/` отдаёт HTML-страницу, `repo/` и `repo/Packages` — 200. Confirm в очереди запускает compat-транзакцию; устаревший download-lock не блокирует Install/Modify серыми кнопками.
- **Sources и каталог.** Исправления build 4/5 сохранены: удалён iOS 27 KVC `_badge`, refresh использует публичные API, `CatalogSanitizer` защищает от дублей package ID.
- **Runtime без встроенных демо.** Осталось две секции: установленные JS-твики и Kernel R/W/RemoteCall. System Console, Logs и Policy по-прежнему в Settings.

## Другие визуалы

- **Gravity 2.0.0** — новый Larp CoreMotion/NSInvocation core: `tilt`, `fall`, `shake`; strength/bounce. Live: 35 Home Screen иконок, восстановление через `on_cleanup`.
- **Snow** — CAEmitter-снег; density/size/speed/fillScreen.
- **Icon Shapes** — circle/heart/tripleDrop; live на 13 иконках.
- **Icon Bounce** — непрерывный bounce/wiggle; `lift`.
- **Cylinder** — перспектива; rotation/reverse.
- **Sileo Orbit** — плавающая иконка Sileo; speed/size/range.

Все шесть — persistent JavaScript-твики с manifest v1, `config`, `on_cleanup`, `background: persist`. Пользовательские dylib и SpringBoard extensions не загружаются; native-мосты — фиксированный код приложения.

## Что реально проверено

- Debug-сборка подписана, установлена и запущена на iPhone 14 Pro, iOS 27.2.1 (24B156).
- Финальный обычный прогон: `TEST SUCCEEDED`, **49 выполнено, 7 live пропущено, 42 прошло, 0 падений**. Live-тесты запускаются только с `TEST_RUNNER_SILEO_LIVE_TWEAK_DEMO=1`.
- Live Sileo Orbit: `sileo_icon_orbit_apply -> ok: Sileo Orbit applied...` → `LIVE_ORBIT_APPLY=true`; после паузы `sileo_icon_orbit_stop -> ok: Sileo Orbit removed.` → `LIVE_ORBIT_STOP=true`.
- Live visibility: Gravity 2.0.0, Snow, Icon Shapes, Icon Bounce, Cylinder и Sileo Orbit по очереди применились и снялись через JS bridge.
- Live persistence: Gravity и Sileo Orbit пережили `RemoteCallBridge.suspendForBackground()` без cleanup; после foreground RemoteCall пересоздался, затем `engine.stop` вызвал оба cleanup.
- Live на устройстве после build 6: автоматически удалены 4 retired test packages (`opensafari`, `openapp`, `fixtures.aurora`, `fixtures.library`), обновлены pin/каталог/welcome до 6, `Packages` загрузил 6, лог показал `Built-in library index re-pinned`, а `lastError` источника стал `None`.
- Live на устройстве после build 7: локальный review открылся при активной очереди и лог показал `Local review install button ... enabled=true queue=4`; очередь не очищалась и осталась доступной.
- Live локальная установка: при очереди из 4 действий установлены локальные Gravity 1.0.0 и Sileo Orbit 1.0.0; AppModel снял только queue-действия для этих двух пакетов, а Icon Bounce и Icon Shapes остались в очереди. Приложение осталось живо, новые Sileo crash/panic-отчёты не появились.
- Ранее подтверждены: `ds_run()`/libkrw (`selftest rc=0`), RemoteCall/SpringBoard, `UIApplication.openURL:options:completionHandler:` → MobileSafari, настоящий respring (SpringBoard PID 37→625, teardown до payload), OS background + SIGKILL без новых `panic-full-*`.
- Публичная библиотека: `library.json` и `repo/Packages` содержат 6 пакетов, `DemoSileoOrbit-1.0.0.deb` доступен по HTTPS, удалённые Open Safari/Lumen отдают 404.
- **Debug-хуки.** Актуальные Debug-env: `SILEO_DEBUG_SHOW_PACKAGES`, `SILEO_DEBUG_REFRESH_SOURCES`, `SILEO_DEBUG_AUTOSTART_RUNTIME`, `SILEO_DEBUG_OPEN_LOCAL_DEB`, `SILEO_DEBUG_APPLY_UPDATES`, `SILEO_DEBUG_INSTALL_FROM_REPO`, `SILEO_DEBUG_REPO_COUNT`, `SILEO_DEBUG_APPLY_REMOVALS`, `SILEO_DEBUG_RUNTIME_PREFLIGHT`, `SILEO_DEBUG_ALT_ICON`. Небезопасные хуки `SILEO_DEBUG_ORBIT_OFFLINE_DISABLE`, `SILEO_DEBUG_DOUBLE_SUSPEND` и `SILEO_DEBUG_UI_AUDIT` удалены. В Release env-хуков нет; IPA не содержит `.deb` (проверено `unzip -l`, 0 файлов).

## Известные ограничения

- **Unsigned IPA** — обычная установка невозможна; нужна ваша подпись/переподпись. v1.0.0 не помечен prerelease, но предупреждение о kernel-рисках и известных ограничениях lara остаётся в силе.
- **Визуальный осмотр глазами** недоступен на этом Hackintosh (iPhone Mirroring нет). Применение Sileo Orbit подтверждено native-логами и live-тестом, но не скриншотом/записью экрана.
- **Force kill.** `on_cleanup` не выполняется, если приложение убито из app switcher; native-эффект может остаться до respring. При respring/terminate cleanup выполняется.
- **Наблюдение по стабильности (до build 8).** 29.12 в 22:18 (локальное время устройства) появился `panic-full` с причиной `sbflush`. Он произошёл на build 7, до установки build 8. `sbflush` — известный риск forceful kill при активном RemoteCall; отдельный стресс-тест этого сценария остаётся в roadmap.
- **Наблюдение по стабильности (во время проверки build 9).** При попытке тестового запуска с уже активным RemoteCall предыдущий процесс был принудительно убит (`SIGKILL`) до нового запуска; это дало ещё один `panic-full` `sbflush` (22:52, счётчик 59). Это не дефект UI-изменений, а сохраняющийся риск forceful kill; добавлен ранний suspend на `willResignActive`, но гарантировать очистку при SIGKILL без callback невозможно. Дальнейшие проверки выполнялись без убийства процесса с активным RemoteCall.
- **Watchdog panic в live-тестах.** `panic-full-2026-12-29-235909.0002.ips` (23:59) — `watchdog timeout: no checkins from watchdogd in 90 seconds`. Он появился в комбинированном opt-in live-прогоне: Safari-тест оставил тестовый хост в фоне, а следующие kernel-тесты продолжили инициализацию kernel/RemoteCall. Это не обычный foreground-сценарий приложения: AppDelegate при уходе в фон штатно отцепляет RemoteCall/carrier. Safari-тест переименован в `testLiveZOpenURLThroughSpringBoard` и должен выполняться последним; destructive respring по-прежнему запускается только отдельно.
- **Наблюдение build 14.** При попытке повторного `xcodebuild test` поверх активного RemoteCall (на устройстве были включены твики) установка тестового хоста дала `sbflush` panic — файл `panic-full-2026-12-30-011912.0002.ips` (10:19 локального времени). Устройство перезагрузилось, после reboot Debug build 14 установлен и запущен. Это известный риск замены приложения при живом RemoteCall, не ошибка queue-режима; всего `panic-full` — **61**, новых после reboot нет.
- **Очередь установки (UI, отложено).** В режиме `Sileo install queue` (по умолчанию в build 14) Install/Update/Replace и Update All снова проходят через оригинальный Downloads-popup. На iOS 27 он всё ещё может показать белую плашку на весь экран с обрезанной синей кнопкой внизу. Режим `Package card switches` сохраняет прежний обход попапа. Это [`ROADMAP.md`](../Docs/ROADMAP.md), раздел 3a.
- **Trust.** Встроенная библиотека не подписана Ed25519; после HTTPS-pin она Trusted, но origin не подтверждён криптографически. Пользовательский источник при смене digest без подписи становится Unknown; локальный `.deb` всегда Unknown и требует подтверждения.
- **Старый Gravity.** Установленный Gravity 1.0.0 или 2.0.0 не удаляется автоматически, потому что его ID и версия 2.0.1 всё ещё публикуются: в Packages он остаётся доступным обновлением. Retired-пакеты, которых больше нет в каталоге, удаляются.
- In-app JS→deb builder пока отсутствует и вынесен в [`ROADMAP.md`](../Docs/ROADMAP.md). Native libraries/SpringBoard extensions, XZ/zstd и maintainer scripts не поддерживаются. CoreMotion-режимы `tilt`/`shake` зависят от состояния SpringBoard.
- Конфликтующие визуальные эффекты могут сочетаться непредсказуемо; применяйте и снимайте их осознанно.

## Проверочная сборка

```sh
xcodebuild -project Sileo-lite.xcodeproj -scheme Sileo-lite -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath /tmp/SileoLiteReleaseDerived \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
```

Артефакт релиза: `Sileo-lite-v1.0.0-unsigned.ipa` (CFBundleShortVersionString 1.0.0, CFBundleVersion 15; bundle `HayaraLV.Sileo-lite`).

SHA-256 IPA: `19be4adc8cc1bdd64cac2c81b1b04a8579ccdd3c40cd3b13c0b7a78cb76dd1f0`
