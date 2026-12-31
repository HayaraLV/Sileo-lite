# Sileo-lite: состояние и roadmap

Обновлено: 2026-12-31. Это рабочий план, а не обещание сроков. Всё, что помечено «проверено», подтверждено сборкой/тестами/логом на физическом iPhone 14 Pro (iOS 27.2.1), если не указано иное. **Поддержка:** все устройства на **iOS 27.0–27.2.1**; протестировано на **iPhone 16 Pro и iPhone 14 Pro (оба на iOS 27.2.1)**.

## Уже сделано

### Стабильность

- [x] Упорядоченный lifecycle для `ds_run` / RemoteCall: `on_cleanup` → RemoteCall destroy → `ds_fini()` перед respring и terminate.
- [x] Background: остановка persistent-твиков, `ds_suspend_carrier()`, foreground `ds_resume_carrier()`, повторный RemoteCall без повторного `ds_run()`.
- [x] Live-тест background/foreground цикла: carrier resume `rc=0`, RemoteCall пересоздан, teardown завершён, новых panic-логов нет.
- [x] Gravity 2.0.0 на новом Larp CoreMotion/NSInvocation core: live 35 иконок, Tilt & Shake, штатный `on_cleanup` → `sileo_gravity_stop`.
- [x] Gravity 2.0.1 (build 11): cleanup, не выполненный при отсоединённом RemoteCall, запоминается и повторяется при следующем connect; выключенный пакет дополнительно получает force-stop. Tilt/shake: 20 Гц CoreMotion, порог 0.5 g, восходящий shake-импульс с magnitude 1.5. Проверено сборкой и тестами; физическое встряхивание не автоматизировано.
- [x] v1.0.0: обычный прогон 53 теста (44 прошло, 9 live пропущено). Safari-тест перенесён последним (`testLiveZOpenURLThroughSpringBoard`), после чего полный недеструктивный live-прогон прошёл: 52 теста, 0 падений. До этой перестановки комбинированный прогон с Safari-тестом в середине дал watchdog panic (счётчик `panic-full` — 60); один Snow/Icon Shapes/Icon Bounce/Cylinder прогон получил временные `libkrw` timeouts и прошёл при повторе. Destructive respring не запускался.
- [x] **Build 13: lifecycle-hang исправлен.** `RemoteCallBridge` сериализует `connect()` и `suspendForBackground()`: background-цикл резервируется сразу, suspend ждёт до 10 с уже идущую инициализацию, новый connect во время цикла отклоняется, foreground ждёт завершения suspend. Устранена гонка, из-за которой `Session initialization failed` блокировал cleanup Gravity/AniTime. Live: отложенный cleanup и connect↔suspend прошли.
- [x] **Build 13: PNG в Orbit выбирается нажатием на строку.** Удалена неработавшая accessory-кнопка; `image`-поле открывает picker, заполненное — меню замены/сброса. Live native apply/cleanup Orbit сохранён; сам тап не снят на видео (iPhone Mirroring недоступен).
- [x] **Build 13: Snow исправлен на сверху-вниз**, `emissionLongitude π`; unit-тест обновлён. Визуально на экране не записывалось.
- [x] **Build 13: Icon Shapes square и custom PNG-маска** (alpha-канал), live apply/restore подтверждён; `tripleDrop` убран из picker, но остаётся в native.
- [x] **Build 13: новые Status Clock, Status Bar Colors и Island Glow** — live apply/cleanup, config, pending cleanup и force-stop. Island Glow требует Dynamic Island.
- [x] **Build 13: проверки.** Обычный прогон — 57 выполнено, 13 live пропущено, 44 прошло, 0 падений; полный недеструктивный — 56 тестов, 0 падений. `panic-full` — 60, новых нет. Debug build 13 установлен и запущен; каталог и welcome — 8 пакетов, Runtime не стартовал.
- [x] **Build 14: очередь Sileo и авто-активация.** Install/Update/Replace и Update All из репозитория по умолчанию проходят через оригинальный queue-попап с Confirm. После успешной установки свежие persistent JS-твики включаются автоматически; при неготовом Runtime enabled-флаг ждёт следующего подключения. Ручные переключатели сохранены. Выбор режима — **Settings → Sileo-lite → Tweak Activation** (`Sileo install queue` / `Package card switches`). Обычный прогон изменённого кода (перед bump версии): 58 выполнено, 13 live пропущено, 45 прошло, 0 падений. Release 14 собран; Debug 14 установлен после reboot. Повторный test-прогон поверх активного RemoteCall дал `sbflush` panic 61; kernel/RemoteCall-путь не менялся.
- [x] **Build 15: Featured с удалённым контентом.** Первая вкладка заполняется из `site/featured.json` (main, raw) без обновления IPA: баннеры, объявления, карточки репозиториев, избранные твики, кнопки `openSources`/`openPackages`/URL. Исправлен lookup классов под модуль `Sileo_lite`, удалён внешний canister-фид, добавлен fallback кеша. Первый запуск выявил nil-tint crash, исправлен; после пересборки на iPhone 14 Pro `Featured feed rendered :: remote=yes`, новых crash/panic нет (`panic-full` — 61). Формат/редактирование — в [`FEATURED.md`](FEATURED.md).
- [x] **Build 16: очередь, «Продолжить» и честные переключатели.** Исправлены пустая плашка очереди, бар и Confirm/Clear на iOS 26, кнопка завершения стала `Продолжить` без `exit(0)`. Queue-авто-активация твика работает только при живом Runtime; переключатели показывают ON только у реально запущенного engine. Release build 16 (1.0.0, CFBundleVersion 16) собран без подписи, IPA проверен `unzip -t` (arm64, 0 `.deb`); Debug-проверки на iPhone 14 Pro прошли, новых crash/panic нет.
- [x] **Build 17: нижний tab bar после «Продолжить».** `PopupDockView` больше не перехватывает касания: `hitTest` всегда возвращает `nil`, поэтому после закрытия popup вкладки снова нажимаются. Release build 17 (1.0.0, CFBundleVersion 17) собран без подписи, IPA проверен `unzip -t`.
- [x] Live Snow, Icon Shapes (включая square/custom), Sileo Orbit (включая custom PNG), Status Clock, Status Bar Colors, Island Glow: native apply/cleanup каждого через JS bridge.
- [x] Live Sileo Orbit: настоящая иконка приложения применена в SpringBoard, cleanup снял окно; эффект пережил RemoteCall suspension в background и был снят после foreground.
- [x] Visual-эффект с `background: persist` переживает RemoteCall suspension, не снимается при уходе в Home Screen.
- [x] Destructive live respring: teardown до payload, SpringBoard PID 37→625, завершение приложения после respring; новых `panic-full` нет (57 файлов до и после).
- [x] Реальный background через Safari + SIGKILL фонового процесса (DEBUG env): carrier приостановлен, SpringBoard жив, новых `panic-full` нет.
- [x] Sources pull-to-refresh crash на iOS 27 (`_badge` KVC) исправлен; каталог защищён от дублей package ID. Проверено реальным refresh-путём на устройстве.
- [x] Завершение background-приложения больше не блокирует main-thread на ANE teardown: cleanup ставится в очередь, watchdog-падение при graceful terminate устранено.
- [x] `/repo/` получил HTML landing page; `repo`, `repo/`, `Packages` и `.deb` проверены по HTTPS (200/301).
- [x] Confirm в очереди запускает compat-транзакцию; после завершения download-lock сбрасывается, а кнопки Install/Modify не блокируются устаревшим lock.
- [x] Вкладка Packages показывает весь каталог репозитория, а не только установленные пакеты; на устройстве подтверждён `Package list loaded ... count=6`.
- [x] Встроенная библиотека автоматически пере-пинит изменённый HTTPS-index при публикации; пользовательские источники по-прежнему требуют проверки смены digest.
- [x] IPA больше не содержит `.deb`; в build 28 публикуются 13 пакетов (восемь визуалов и пять Cyanide/Lightsaber JS-твиков). Четыре старых встроенных test/demo-пакета автоматически удалены с устройства, устаревшие queue-действия отброшены.
- [x] **Cyanide-style JS и обычные `.deb`:** JSON-источники с `repoName`/`author`/`tweaks[]` и HTTPS `scriptURL` разбираются в пакеты каталога; прямые `.js`-твики и обычные `.deb` без `SileoLite/manifest.json` проходят тот же verifier/security pipeline. `@param`-поля показываются в Configure с явным **WARNING** (эвристика по комментариям). Лимиты: JSON 512 KiB, 256 tweaks/источник, JS 512 KiB.
- [x] **Встроенный JS в JSON (`packages[].script` + `prefs[]`) и `pref()`:** inline-script источник разбирается без сетевой загрузки скриптов; `prefs[]` (`switch`/`slider`/`number`/`text`/`color`) конвертируются в поля Configure с WARNING, `pref(key)` возвращает типизированные значения в рантайме и sandbox. Анализатор понимает `??` и `?.` (современный JS поверх Esprima 4). Проверено на живой inline-script ленте из пяти твиков.
- [x] **Import Local .deb вместо Wishlist:** кнопка «Список желаний» удалена из Packages и заменена рабочим Import Local .deb; действия Wishlist убраны из карточек пакетов. Удаление репозитория в Sources теперь требует подтверждения (Cancel/Remove), защищённый встроенный источник по-прежнему не удаляется.
- [ ] **Известный баг: залипший enabled-переключатель после relaunch.** После перезапуска приложения ползунок/позиция параметра сохраняется, но если твик был включён, его больше нельзя выключить — switch/выключение не снимает активный эффект. Нужно воспроизвести на iPhone 14 Pro, проверить restore enabled-состояния и отправку cleanup при старте, исправить и покрыть тестом.
- [x] Локальный `.deb`: Install больше не блокируется непустой очередью. После успешной установки заменяются только queue-действия для изменившихся пакетов; на устройстве подтверждено `Local review install button ... enabled=true queue=4`, затем реальными локальными установками Gravity и Sileo Orbit при очереди 4 (она стала 2; Icon Bounce/Icon Shapes сохранились).
- [x] Встроенные **Install/Update** и **Update All** применяют действия напрямую через `applyBuiltInQueueActions`, без белого Downloads-popup; Update All обновляет только update-действия, pending install-действия сохраняются. На устройстве Gravity обновлён до 2.0.0, остальные репозиторные твики установлены.
- [x] Категории внутри репозитория показывают установленные пакеты; `repository category count :: Tweaks=6`.
- [x] Orbit cleanup: перед выключением RemoteCall переподключается; при неудаче cleanup запоминается и выполняется на следующем соединении; при connect с выключенным Orbit вызывается force-stop. На устройстве после потери RemoteCall лог показал `Sileo Orbit cleanup checked :: disabled`.
- [x] Stacked remote teardown защищён generation guards и serial cleanup queue; pending teardown при активном `ds_run`.
- [x] Preflight `ensureRuntimeReady`: готовые Kernel R/W/RemoteCall переиспользуются, выполняющаяся инициализация ожидается, второй `ds_run` не запускается. На устройстве `first=true second=true` и `Runtime already ready; skipping startup`.
- [x] Повторный background/inactive больше не вызывает повторный `ds_suspend_carrier`: suspend идемпотентен. Добавлены retry connect и ранний suspend на `willResignActive` для app-switcher force-quit.
- [x] Исправлен stack overflow `RepoManager.repoList → Repo.init → installedPackages → repoList`: `Repo.reloadInstalled` читает installed напрямую.

### Твики и UI

- [x] Manifest `activation`: `persistent` (switch) и `action` (кнопка Run, engine освобождается сразу).
- [x] `on_cleanup(function)` — общий контракт восстановления для будущих цветовых/визуальных твиков.
- [x] Generic native visual bridges: Gravity (`tilt/fall/shake`, strength, bounce), Snow (density/size/speed/fillScreen), Icon Shapes (circle/heart/square/custom PNG), Sileo Orbit, AniTime, Status Clock, Status Bar Colors, Island Glow; `on_cleanup` для каждого.
- [x] Собственный Sileo Orbit: PNG настоящей иконки из app bundle → SpringBoard overlay → две `CABasicAnimation`; параметры speed/size/range, `background: persist`, cleanup.
- [x] Sileo Orbit 1.1.0: собственный PNG через новое config-поле `image`; `SileoImageStorage` нормализует любой PNG в прозрачный квадрат 512×512, поэтому размер файла/пропорции не меняют размер на экране; отображаемый размер задаёт только параметр `size`. Live-тест `LIVE_ORBIT_CUSTOM_APPLY=true` / `STOP=true` прошёл.
- [x] AniTime 1.0.0: lock-screen character clock из Larp `AnimeClock.h`/FlexClock с анимированными/статическими цифрами, секундами, высотой, offset и tint. Добавлены bridge-функции `sileo_anitime_*`, `on_cleanup`, pending cleanup, force-stop и 22 оригинальных GIF-ресурса. Live-тест apply/stop прошёл.
- [x] Config-UI `image`: нажатие на строку открывает выбор PNG в Files; заполненное поле — меню «Change PNG… / Use Built-in / Cancel»; нормализация 512×512 и сохранение в app-контейнере. Pre-b13 неработавшая accessory-кнопка удалена.
- [x] `background: persist` в manifest: native-эффект остаётся в SpringBoard после ухода приложения в фон; RemoteCall/carrier всё равно отключаются.
- [x] Runtime-управление перенесено из нижней вкладки в секцию **Runtime** внизу меню по аватару на Featured; News-вкладка удалена, вкладок четыре. Секция меню содержит только preflight/запуск Runtime — список твиков из неё убран, чтобы не ломать вёрстку меню. Твики остались в **Packages**: в карточке пакета switch включения/выключения, **Run** для action-твиков и **Change** для конфигурации; включение при незапущенном Runtime предлагает его запустить.
- [x] Удаление свайпом применяет `.remove` напрямую; шесть pending removals применились одной транзакцией.
- [x] Альтернативные иконки: 28 вариантов (26 официальных Sileo + Larp/Terminus из 1024px ассетов); выбор и возврат на stock проверены на устройстве.
- [x] Карточка установленного пакета: кнопка **Change** для любого непустого `config`.
- [x] `color` редактируется системным `UIColorWell`; sliders, toggles, pickers уже были и остаются.
- [x] **Восемь визуалов в репозитории (build 13):** Gravity 2.0.1, Snow 1.0.0, Icon Shapes 1.1.0, Sileo Orbit 1.1.0, AniTime 1.0.0, Status Clock 1.0.0, Status Bar Colors 1.0.0, Island Glow 1.0.0. One-shot Open Settings/Open Safari, Lumen/Aurora fixtures и демо Icon Bounce/Cylinder выведены из поставки и публикации; их установленные пакеты удаляются автоматически. В build 28 добавлены Hide Dock, Dock Color, Hide Search Pill, Floating Icons и Dump Views; Hide Home Bar не публикуется из-за заблокированного `dz_zero_system_file_page`.

### Библиотека

- [x] GitHub Pages: [hayaralv.github.io/Sileo-lite/](https://hayaralv.github.io/Sileo-lite/).
- [x] `site/library.json` с восемью визуальными твиками; `site/welcome.json` для приветствия с заявленной поддержкой iOS 27.0–27.2.1.
- [x] Debian-репозиторий `site/repo/` с `Packages` и `debs/*.deb`; он встроен в приложение как источник **Sileo-lite Library**.
- [x] `Tools/build_library_site.py` собирает `.deb` из исходников во временный каталог и публикует только репозиторий; отдельные demo-`.deb` в IPA не входят.
- [x] Генератор [`Tools/build_library_site.py`](../Tools/build_library_site.py) проверяет id/version и SHA-256, копирует пакеты и пересобирает индексы.
- [x] Welcome-экран в приложении: получает greeting и список пакетов с сайта при холодном запуске, показывает offline fallback, не устанавливает пакеты и не запускает kernel.

### Документация

- [x] [`Docs/TWEAK_AUTHORING.md`](TWEAK_AUTHORING.md): все способы и возможности (one-shot/persistent/native visual bridges/RemoteCall), manifest, config, lifecycle, сборка `.deb`, публикация в библиотеку, checklist.
- [x] [`Docs/TESTING.md`](TESTING.md): матрица, live-тесты, ограничения.
- [x] README и release notes обновляются вместе с артефактом.

## Следующие шаги

### 1. In-app JS → `.deb` builder (отложено по решению пользователя)

Статус: **roadmap / не начато**. Сейчас твик создаётся вручную: `main.js`, `manifest.json`, затем `Tools/build_sileolite_deb.py`. В приложении сборщика пока нет.

Когда дойдёт очередь:

- редактор `manifest.json` (id, name, version, author, activation, minIOS, permissions, config);
- выбор иконки для создаваемого твика из встроенного набора `Sileo-lite/Assets.xcassets/Category icons/` (32 готовых типа иконок: addons, administration, applications, development, games, multimedia, networking и т.д.) — использовать эти ассеты как библиотеку иконок в будущем in-app builder;
- редактор JavaScript с проверкой Esprima и тем же `SecurityAnalyzer`/mock sandbox, что и для импорта;
- предварительный просмотр сгенерированного `control` и списка файлов;
- сборка ar + plain tar (gzip/bzip2 по желанию) полностью на устройстве;
- запись `.deb` в Documents и экспорт через share sheet / AirDrop;
- тесты: roundtrip «собрать → импортировать своим же `PackageManager` → сверить SHA/manifest», path traversal, лимиты, запрет native runtime;
- никаких maintainer scripts, подписи или native-инъекций даже в будущем.

Почему отложено: сначала нужны надёжная модель твиков, реальные визуальные примеры (Gravity, Snow, Icon Shapes, Sileo Orbit, AniTime, Status Clock, Status Bar Colors, Island Glow) и публичная библиотека. Сборщик должен переиспользовать уже проверенные manifest/verifier/sandbox, а не создавать второй несовместимый формат.

### 2. Следующие визуальные твики

Уже есть: Gravity 2.0.1 (tilt/fall/shake), Snow, Icon Shapes 1.1.0 (square/custom PNG), Sileo Orbit 1.1.0 (custom PNG), AniTime 1.0.0, Status Clock, Status Bar Colors и Island Glow. Кандидаты дальше:

- [ ] **Realtime-применение параметров** при перетаскивании ползунков (отложено пользователем). Сейчас изменения конфигурации не обновляются в реальном времени; нужно исправить `tableView.cellForRow(at:)` в `SileoConfigViewController` и добавить preview-callback без полного teardown.
- [ ] **Задержка 5 секунд между применениями** (отложено пользователем). Чтобы избежать внезапных kernel panic при частых применениях, между каждым `saveConfiguration` нужно делать паузу в 5 секунд.
- [ ] **Анимационный «всплеск» при включении твика** (отложено пользователем). В первые миллисекунды виден эффект/загрузка всех элементов, затем остаётся только выбранный; нужно убрать промежуточное состояние/повторный запуск.
- [ ] **Картинки твиков из repo** (отложено пользователем). Добавить парсинг screenshot/icon URL из `Packages`/`library.json` и показ в карточке пакета.

- accent/color tweaks для SpringBoard (подсветка иконок/dock) с `on_cleanup`;
- скрытие/изменение подписей, размеров иконок, blur/alpha/depth;
- сетка Home Screen / dock columns / hide icon labels / upside-down из native-кода Larp — только после отдельной безопасной проверки и cleanup;
- расширение Gravity (наклон, сила shake) после стресс-тестов.

Критерий готовности каждого: `.deb` с manifest, `activation` и config; `on_cleanup` возвращает исходное состояние; обычные unit-тесты; opt-in live-тест на iPhone; запись в `site/library.json`; отсутствие новых panic в `systemCrashLogs`.

### 3. Lifecycle и стабильность

- [x] Подтверждённый respring → завершение приложения → проверка отсутствия panic: выполнено destructive live-тестом; сам WebKit respring payload остаётся best-effort и требует ручного повтора через UI.
- [ ] Прогон нескольких background/foreground циклов подряд с Gravity и Sileo Orbit.
- [ ] **sbflush при forceful kill/замене при активном RemoteCall:** в логах уже три `sbflush` (22:18 и 22:52 — принудительное завершение, 10:19 build 14 — повторная test-установка поверх живых твиков) плюс тестовый watchdog-инцидент 23:59; всего `panic-full` теперь **61**. Добавлен suspend на `willResignActive`, но нужен отдельный безопасный стресс-сценарий: активный RemoteCall → штатный app switcher → kill, затем проверка очистки сокета. Прямой SIGKILL/замена приложения без callback гарантировать нельзя.
- [x] Повторный аудит lifecycle-путей respring/terminate/background (build 10) не выявил нового небезопасного пути; исправления build 9 (идемпотентный suspend, ранний `willResignActive`, preflight без повторного `ds_run`, retry connect, stack-overflow fix) сохранены. Force-kill без callback остаётся известным ограничением.
- [ ] Автоматическая проверка `systemCrashLogs` после тестового прогона.
- [ ] Явная диагностика незавершённого teardown в UI при следующем запуске.

### 3a. Очередь установки и экран пакета (отложено пользователем)

- [x] Встроенные **Install/Update/Replace** и **Update All** больше не зависят от Downloads-popup и применяют действие напрямую. Для ручных queue-действий (особенно remove) popup пока остаётся исходным.
- [x] **Build 16: белая плашка на весь экран с обрезанной синей кнопкой внизу** после нажатия на пакет в Packages → «Очередь» / синяя «Изменить». Причина: `DownloadsTableViewController` не вызывал `reloadData()` при открытии popup, поэтому таблица была пустой, а `footerViewHeight` оставался 0 (кнопка уходила за экран). Теперь данные очереди загружаются в `viewDidLoad`/`viewWillAppear` и при обновлении `DownloadManager`; на iPhone 14 Pro лог подтвердил `rows=[1,0,0,0,0,0]`, `frame=(0,0,393,852)`, `footer=(0,690,393,128)`.
- [x] **Build 16: кнопка «Продолжить» и переключатели твиков.** Завершение очереди показывает `Продолжить` и остаётся в приложении вместо `exit(0)`. Авто-активация queue-твика срабатывает только при живом Runtime; при выключенном Runtime пакет не получает скрытый enabled-флаг. Переключатели ON только при реально запущенном engine, поэтому «включённый, но не работающий» твик больше не выглядит активным.
- [x] **Build 16: бар очереди и кнопки на iOS 26.** `TabBarController` использует невидимый docking view в полноэкранном root вместо `tabBar`, чтобы `LNPopupController` не помещал popup bar/content в короткий `_UITabBarContainerWrapperView`. На iPhone 14 Pro подписи бара снова отображаются (`В очереди` / `N пакетов`), hit-test попадает в `DownloadConfirmButton`/`UIButton`, Confirm и Clear работают без падения.
- [ ] После ремонта popup проверить полный сценарий: install → confirm → transaction → Done/позже → повторный Install/Replace → удаление старой версии.

### 4. Библиотека и формат источников

- [ ] Подписанный JSON-индекс `.sig` для библиотеки (Ed25519 public key в приложении/инструкции).
- [ ] Автоматическая публикация `site/` в `gh-pages` из CI после изменения `library.json`.
- [ ] Скриншоты/демо-ролики визуальных твиков (без выдачи их за подтверждённое поведение до live-теста).
- [ ] Версии/архив старых `.deb` и changelog в карточке сайта.
- [ ] Проверка exact SHA-256 скачанного `.deb` на сайте (уже есть в `library.json`/`Packages`; добавить ручную кнопку verify).
- [ ] **Миграция собственного формата Sileo-lite с `.deb` на `.ldeb` (отложено).** Переход к стандартным deb-твикам без собственной структуры Sileo-lite: собственные manifest-пакеты позже получат расширение `.ldeb`, при этом поддержка уже созданных старых `.deb` сохранится. Cyanide-совместимые твики остаются обычными `.deb`/`.js`, как сейчас. Пока формат не менять. **Не забыть обновить инструкции для разработчиков** (`Docs/TWEAK_AUTHORING.md`, `DemoTweaks/README.md`, `README.md`) при переходе.

### 5. Инфраструктура и безопасность

- [ ] Изоляция JS-исполнения на уровне процесса/памяти (сейчас JSContext + кооперативные лимиты).
- [ ] Ограничение одновременных persistent JS engine и общий lock/очередь для C-моста Gravity.
- [ ] Подпись IPA/распространение для обычных пользователей; пока beta-ассет unsigned и помечен «не пригодна к использованию».
- [ ] CI-сборка и автоматические тесты на подключённом устройстве там, где это возможно.

### 6. Расширение поддержки твиков

Статус: **roadmap / не начато**. Цель — чтобы через Sileo-lite можно было ставить и безопасно запускать более широкий класс визуальных и UI-твиков, не расширяя привилегии JS-песочницы.

- [ ] Каталог поддерживаемых точек расширения: SpringBoard-иконки, dock, подписи, blur/alpha/depth, статус-бар, обои, Lock Screen; для каждой — версия iOS, manifest-разрешение и `on_cleanup`.
- [ ] Новые безопасные native visual bridges по образцу Gravity/Snow/Icon Shapes/Orbit/Time/Status Clock: параметры, preview, `on_cleanup`, pending cleanup и force-stop.
- [ ] Единый manifest для расширений: `runtime`, `activation`, `permissions`, `minIOS`, `config`, зависимости и явные требования к respring (например, только для изменений Home Screen layout).
- [ ] Проверка совместимости с iOS 27.0–27.2.1 и матрица «твик × функция × устройство» в `Docs/TWEAK_AUTHORING.md`.
- [ ] Лимиты и изоляция: один persistent engine на твик, общий lock для C-моста, таймауты, запрет native dylib/MobileSubstrate и maintainer scripts.

### 7. Песочница тестирования твиков и прогноз respring / kernel panic

Статус: **roadmap / не начато**. Нужна отдельная песочница, которая до реального запуска показывает, что твик будет делать и чем это грозит устройству.

- [x] **Safe Mode (безопасный режим):** запуск твика в изолированной песочнице. Если песочница определяет необходимость респринга, твик на телефоне не запускается. Песочница проверяет все вызовы bridge-функций и статически анализирует JS-код на потенциально опасные операции.
- [ ] **Изолированный mock-запуск:** выполнить твик в JSContext с mock-объектами SpringBoard/RemoteCall/kernel-моста и виртуальными часами; фиксировать бесконечные циклы, утечки таймеров, неверные аргументы, отсутствие `on_cleanup`, попытки записи в системные пути.
- [ ] **Сценарии жизненного цикла:** виртуально прогнать install → enable → background → foreground → disable → cleanup и показать, останутся ли эффекты, нужен ли respring и есть ли риски паники/зависания.
- [ ] **Вердикт:** «безопасно», «нужен respring», «высокий риск kernel panic / не запускать» с объяснением причин; отдельно предупреждать о необратимых изменениях и отсутствии cleanup.
- [ ] **Opt-in live-проверка только после статического вердикта:** на тестовом устройстве с watch за `systemCrashLogs`, автоматическим teardown и обязательным подтверждением; опасные сценарии не исполняются автоматически.
- [ ] **UI:** экран «Песочница» в настройках/карточке пакета с кнопкой «Проверить», отчётом по пунктам и понятным итогом; без реального respring/reboot на этапе проверки.
- [ ] **Тесты:** фикстуры safe / respring-only / kernel-panic-risk / бесконечный цикл / без cleanup; проверка, что песочница не вызывает реальные native-функции и не выполняет destructive payload.

### 8. Будущие дополнения

Статус: **roadmap / не начато**.

#### Системные настройки

- [ ] **Перевод системных блоков настроек.** Локализация системных разделов и служебных надписей Sileo-lite, а не только пользовательских строк.

#### Эксплойты и совместимость

- [ ] **Защита от запуска несовместимых эксплойтов и патчей.** Проверка устройства/iOS перед запуском и отказ от неподходящих комбинаций.
- [ ] **Предупреждение о неподдерживаемой версии iOS или устройстве.** Явный баннер/диалог с объяснением рисков и предложением остановиться.

#### Безопасность

- [ ] **Автоматический бэкап `.plist` перед изменениями и мгновенный откат.** Снимок затронутых файлов до записи и кнопка восстановления одним действием.
- [ ] **Dry-Run — предварительный просмотр системных изменений.** Показать, какие файлы/ключи и как будут изменены, без фактической записи.
- [ ] **Watchdog для зависших системных вызовов.** Таймаут и безопасное прерывание блокирующих вызовов SpringBoard/RemoteCall.
- [ ] **Мастер восстановления после неудачного изменения.** Пошаговый сценарий отката последнего изменения и возврата устройства в рабочее состояние.
- [ ] **Тактильный отклик при важных действиях.** Haptic feedback на ключевых операциях (запуск, сохранение, ошибка, откат).

#### Работа с твиками

- [ ] **Перевод описаний и инструкций твиков.** Локализация `description`/инструкций из manifest и карточек пакетов.
- [ ] **Информация о назначении и совместимости каждого твика.** Явный блок в карточке: что делает, какие iOS/устройства поддерживаются, нужен ли respring.
- [ ] **История установок и удалений твиков.** Журнал действий с временем, версией и результатом.

#### Инструменты разработчика

- [ ] **Редактор для создания и редактирования твиков.** In-app редактор JS/manifest (см. также раздел 1 и раздел 7).
- [ ] **Изолированное тестирование DEB.** Установка/запуск пакета в изолированной среде без реального влияния на SpringBoard.
- [ ] **Просмотр доступных файлов приложений.** Файловый браузер контейнеров/бандлов в пределах разрешённых путей.
- [ ] **Локальный API для управления Sileo-lite с ПК.** Управляемый локальный интерфейс (с авторизацией и ограничением операций) для автоматизации с компьютера.

#### Формат пакетов

- [ ] **Переход к стандартным deb-твикам без собственной структуры Sileo-lite.** Собственные manifest-пакеты станут `.ldeb`; поддержка ранее созданных `.deb` сохранится (обратная совместимость чтения/установки). Cyanide-совместимые `.deb`/`.js` остаются без изменений.
- [ ] **Напоминание: обновить инструкции для разработчиков** при переходе на `.ldeb` — `Docs/TWEAK_AUTHORING.md`, `DemoTweaks/README.md`, `README.md`, а также генератор `Tools/build_library_site.py`/`Tools/build_sileolite_deb.py`.

## Явно вне scope сейчас

- Native dylib/SpringBoard extensions и MobileSubstrate.
- Maintainer scripts (`preinst`/`postinst`/`prerm`/`postrm`).
- Автоматический respring/reboot или автоматический kernel exploit при запуске.
- Гарантия безопасности сторонних твиков: статический анализ и mock sandbox — оценка риска, не антивирус.
