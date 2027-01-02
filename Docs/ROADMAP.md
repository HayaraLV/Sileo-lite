# Sileo-lite: состояние и roadmap

Обновлено: 2027-01-02. Это рабочий план, а не обещание сроков. Всё, что помечено «проверено», подтверждено сборкой/тестами/логом на физическом iPhone 14 Pro (iOS 27.2.1), если не указано иное. **Поддержка:** все устройства на **iOS 27.0–27.2.1**; исторически протестировано на iPhone 16 Pro и iPhone 14 Pro. В этом прогоне build 59 проверен на **iPhone 14 Pro** (SE 2 и iPhone Air — устройства тестера, не подключены); iPhone 16 Pro не тестировался. Публичный релиз — **v2.1.0 (build 58)**; **unsigned IPA и SHA-256 приложены к релизу**. Текущая локальная **Tester Build 2.2.0 (build 59)** на GitHub не выкладывается. Базовый репозиторий: **57 пакетов** (12 визуалов + 45 портов); Cylinder требует `">=49"`, прежние 45 портов и SpringBoard Layout/Floating Dock/MilkyWay — `">=45"`. Исходники в публичный GitHub не входят. Актуальные изменения — в [`CHANGELOG.md`](../CHANGELOG.md); системный API — [`SYSTEM_UI_API.md`](SYSTEM_UI_API.md); лицензии — [`ULTIMATE_ACCESS.md`](ULTIMATE_ACCESS.md); фон — [`TWEAK_AUTHORING.md`](TWEAK_AUTHORING.md); редактор — [`DEVELOPER_STUDIO.md`](DEVELOPER_STUDIO.md).

## Ultimate / Pro — состав и план

**Free остаётся полноценным:** установка пакетов, локальный импорт, JavaScript-твики, RemoteCall/визуальные эффекты, базовая диагностика и библиотека. Ultimate/Pro — **дополнительный слой**, а не урезание Free.

- **Все возможности Free** — базовая установка, запуск, настройка и удаление твиков, библиотека, Sources/Packages/Search, Runtime, RemoteCall и общие визуальные эффекты входят в Free и в Ultimate.
- **Эксклюзивные инструменты разработчика и расширенный Developer Mode** — Developer Studio (проекты, файловый браузер, сборка и автоустановка `.deb`), Premium Library с рецептами SystemUI, импорт существующих папок проектов и расширенные отладочные переключатели; расширенный Developer Mode — в развитии.
- **Продвинутая диагностика** — подробные журналы Runtime/ANE/RemoteCall, экспорт и сравнение сессий, диагностика роста/утечек, контроль подозрительных фоновых и сетевых активностей; базовые проверки уже есть, расширенные отчёты — план.
- **Дополнительные визуальные возможности** — расширенные native-эффекты SpringBoard, Control Center/Dynamic Island материалы, анимации и темы; часть уже доступна через `SystemUI`, остальное — в развитии.
- **Ultimate Repository с эксклюзивными твиками** — отдельный подписанный источник с пакетами только для Ultimate/Pro; инфраструктура источников готова, каталог пока не наполнен.
- **Экспериментальные функции и ранние версии** — ранний доступ к новым системным мостам, opt-in сборкам и функциям до стабильного релиза; пометка experimental обязательна.
- **Расширенные инструменты создания и модификации твиков** — шаблоны, проверка синтаксиса/манифеста, live-trial и анализ respring/panic, импорт ресурсов, упаковка с несколькими файлами и вложенными папками; часть реализована в Developer Studio, sandbox/trial остаётся планом.

> Состав Ultimate/Pro — это направление развития, а не обещание конкретного срока. Free-функции не должны становиться платными; новые возможности добавляются аддитивно и с сохранением старых лицензий.

## v2.1.0 (build 58) — Ultimate Access, защита и Featured

- [x] **Ultimate Access:** единый слой возможностей Developer Studio, Premium Library, расширенных инструментов и ранних функций; Ultimate, Ultimate Pro и Tester получают доступ согласно плану.
- [x] **Удобство:** не‑владельцы получили прямую строку **Import License**; владелец — **Key Manager** для создания и управления доступом с iPhone. Старые локальные экраны выпуска убраны.
- [x] **Key Manager:** все выданные коды видны целиком, с метками **FREE / USED / REVOKED** и счётчиком активаций; работают копирование касанием, свайпы, контекстное меню и **Copy All**.
- [x] **Защита:** локальный секрет выпуска удаляется с iPhone при запуске; управление доступом требует owner‑only административный токен, публичная панель управления с сервера убрана, административные ошибки ограничиваются rate‑limit.
- [x] **Featured:** редакционная лента 2.1.0 с SystemUI, Developer Studio, Premium Library и визуалами.
- [x] **Проверка:** signed Debug, unsigned Release и test target собраны; **136 unit-тестов** на iPhone 14 Pro, 13 opt-in live пропущены, 0 падений; новых panic нет.
- [x] **Релиз:** v2.1.0 с unsigned IPA и SHA-256; IPA build 58 заменила build 57.

## v2.0.0 (build 56) — hotfix выбора папки проекта

- [x] **Existing Project… / Import Folder:** выбор `.folder` переведён на `asCopy: false`; исправлен UIKit-краш «folder import is not supported, use asCopy:false», который приводил к respring при активном Runtime.
- [x] **Релиз:** IPA build 56 заменила build 55 в GitHub Release v2.0.0; SHA-256 и описания обновлены.
- [x] **Проверка:** Debug, unsigned Release и signed `build-for-testing` собраны; **136 unit-тестов** на iPhone 14 Pro, 13 opt-in live пропущены, 0 падений; новых panic нет.

## v2.0.0 (build 55) — Developer Studio, Premium Library и IPA

- [x] **Develop:** нижняя вкладка остаётся **Develop**, заголовок «Developer Studio» показывается только в навигационной панели; проекты удаляются свайпом, кнопка **+** предлагает **New Project** или **Existing Project…**.
- [x] **Premium Library:** рецепты для Dynamic Island, Control Center, SpringBoard и Status Bar с копированием и Share; доступны Ultimate, Ultimate Pro и тестерам.
- [x] **SystemUI:** стилизация Dynamic Island и ключевые developer API подтверждены unit-тестом.
- [x] **Ultimate Access:** журнал выданных лицензий с Revert; тестеры получают все возможности. Revert офлайн-записи локален и не отзывает уже импортированную копию удалённо.
- [x] **Релиз:** unsigned IPA и SHA-256 приложены к v2.0.0; README обновлён.
- [x] **Проверка:** Debug, unsigned Release, signed `build-for-testing`, **136 unit-тестов** на iPhone 14 Pro, 13 opt-in live пропущены, 0 падений. iPhone 16 Pro не тестировался.

## v2.0.0 (build 54) — Featured, Ultimate Access и tint

- [x] **Featured:** новая первая страница с нативными баннерами, секциями и строками пакетов; удалены announcement-карточки; remote `site/featured.json` снова обновляет ленту без пересборки.
- [x] **Ultimate/Pro roadmap:** состав из семи направлений добавлен выше.
- [x] **Ultimate Access:** ключ активации можно получить у владельца и импортировать через Settings → About → Ultimate Access → Import License. Старые лицензии сохранены.
- [x] **UI:** swipe-действия Get/Upgrade/Reinstall используют Tint Color из настроек.
- [x] **Проверка:** 131 unit-тест на iPhone 14 Pro; импорт лицензии Ultimate. iPhone 16 Pro не проверен: DDI сначала не монтировался, затем устройство было заблокировано; Ultimate на нём не активировался.

## v2.0.0 (build 53) — публичный релиз и SystemUI API

- [x] **Dev Studio:** сборка автоматически сохраняется в Documents, устанавливается в Packages и показывает нижний toast; Share-меню убрано. Guide удалён.
- [x] **Пакеты:** в data.tar входят скрытые файлы и пустые папки; просмотр установленного пакета показывает все извлечённые файлы/вложенные папки и открывает текст.
- [x] **SystemUI API:** native CoreMaterial-мост `sileo_system_materials_*` (Control Center modules/background, Dock, Folder, App Switcher, notifications) и namespace `SystemUI` (UIKit/CA, Control Center, Dynamic Island, Lock Screen, Status Bar, Dock, App Switcher, SpringBoard). Только реальные вызовы, без фиктивных успехов.
- [ ] **Проверка build 53:** компиляция и JS-парсинг пройдены; live/unit-прогон на устройстве не выполнен, iPhone 14 Pro был offline. Нужны тесты автоустановки, новых SystemUI-путей, стресс и проверка паник.
- [ ] **Ограничения SystemUI:** универсальные frame/struct-API, hook/swizzle, запись Dynamic Island/ActivityKit и grid-style App Switcher не добавлены; UI-слои и CoreMaterial-рецепты могут сбрасываться системой.
- [ ] **Jinsb/локализация/иконки:** полная совместимость, переводы и массовые иконки `.deb` не завершены.
- [ ] **Паники:** `sbflush` от 01:57 при эксплуатации build 51 не устранён; отдельная диагностика всё ещё нужна.

## Build 52 (RRC) — детали UI, Dev Studio и файлов

- [x] **All On/All Off:** прогресс по количеству обработанных твиков в alert на Packages и в Settings.
- [x] **Dev Studio:** навигация по папкам, `+` создаёт/импортирует в текущей папке; отображается текущий путь; запрет выхода через `..`.
- [x] **Установленные файлы:** тап по файлу открывает read-only просмотр текста (UTF-8/UTF-16, до 4 MiB), кнопка Copy.
- [x] **Build .deb:** введённое имя записывается как Debian `Name`, в manifest `.deb` и имя выходного файла; исходный manifest не меняется. Добавлены `DeveloperStudioTests`.
- [ ] **Паники:** новый `sbflush` panic 01:57:26 (задача Sileo-lite) при эксплуатации build 51 не устранён; в build 52 новых при проверке не было. Нужна отдельная диагностика причины, особенно при завершении/фоне с активным Runtime.
- [ ] **Ручная проверка:** новые UI-сценарии build 52, Runtime-стресс и импорт лицензии.
- [ ] **Jinsb/локализация/иконки:** без изменений — полная совместимость, переводы и массовые иконки `.deb` не завершены.

## Build 51 (RRC) — стабилизация, Dev Studio и лицензии

- [x] **ANE/KRW и recovery.** Рекурсивный ANE-lock, lifecycle try-lock, отложенный `ds_fini` при активном `ds_run`, без автоматического повтора `krw_init`; quarantine RemoteCall прекращает retry и выключает Auto-start; marker respring больше не форсирует запуск Runtime.
- [x] **Фон и таймеры.** JS-таймеры/hook polling на паузе в фоне, кроме `hold`+audio и MilkyWay; возобновление на foreground.
- [x] **Ползунки.** Preview после отпускания пальца без persist/restart; Save дожидается preview. Остаётся ограничение watchdog и ручная проверка на реальном UI.
- [x] **Dev Studio.** Импорт файлов/папок/фото, New Folder, дерево файлов, Guide, подсветка, проверка manifest/JS-синтаксиса, выбор имени твика при сборке `.deb`, защита control-полей.
- [x] **Лицензии.** Планы Tester/DEV/Ultimate/Ultimate Pro/User (No License), revert с подтверждением, проверка при запуске/foreground.
- [ ] **Dev Studio sandbox/trial из редактора.** Проверка на respring/panic, запуск твика сразу из проекта и полноценный файловый браузер остаются в backlog.
- [ ] **Полный Jinsb/.deb.** Assembly-runtime, настоящие `hook`/`always`/глобальный `filter`, часть Lober26-портов, реальная проверка нескольких твиков под нагрузкой.
- [ ] **Локализация.** Новые строки build 51 есть в Base/ru; остальные языки и описания твиков требуют перевода.
- [ ] **Публичный релиз.** Build 51 — локальная device-only сборка; публикация/тег/IPA не выполнялись.

## Build 50 (RRC) — backend bugfix/speed

- [x] **Быстрое включение и меньше зависаний.** Settle переведён на `mode=2` (async-only, как в Cyanide) вместо 50 мс на каждый mutating RemoteCall; live-лог подтвердил `settle mode=2 (async-only)`. DuoBar Capsule включается за 1–2 секунды, Cylinder применяет эффект сразу. Refresh/cleanup и обычные RemoteCall-вызовы больше не ждут 50 мс.
- [x] **Конфигурация без live-применения и без перезапуска.** Изменения слайдеров сохраняются только кнопкой Save и не перезапускают/не включают твик. Если у запущенного скрипта есть `onPrefs`, новая конфигурация применяется без рестарта; иначе — при следующем включении. Ожидание ответа ограничено одноразовым 4-секундным watchdog; поздний callback игнорируется. Добавлены `TweakConfigGateTests`.
- [x] **Вкладка Develop.** Устранён `fatalError` при выборе вкладки; `TabBarController` принимает любой `UINavigationController`. Вкладка доступна по capability `developer-studio` без Developer Mode. Live: `developerMode=false`, вкладка `Develop` есть и открывается без crash (`projects=0`).
- [x] **Ultimate Access и tint.** Строка статуса лицензии обновляется по `UltimateAccess.changedNotification` и при открытии диалога. Tab bar и кнопки объявлений Featured обновляют tint сразу, без перезапуска приложения.
- [x] **Restart Runtime + Respring.** В Settings → Runtime добавлена кнопка с destructive-подтверждением: останавливает твики, освобождает RemoteCall/libkrw, запускает respring и автоматически поднимает Runtime после respring или при следующем запуске. Live: teardown `ok=true`, respring payload показан, затем `Auto-starting Runtime after restart + respring`, Kernel R/W и визуальные твики восстановлены; новых panic из-за сценария нет.
- [x] **DuoBar Capsule/Ring 1.1.1.** iOS 27 рисует Wi‑Fi через общий `STUIStatusBarImageView`; оба порта теперь находят правый image-view перед батареей. Live на Capsule: `wifi=3 cell=2 display=Wi-Fi`, панель восстанавливается после фона. Ring получил ту же правку, но отдельно не запускался.
- [x] **Обновление библиотеки.** Пересобраны 57 пакетов; DuoBar Capsule/Ring опубликованы как 1.1.1 в локальном `site/`. Остальные Lober26-порты и полноценные `hook`/`always`/`filter` по-прежнему вне полной совместимости.
- [ ] **Overlay-твик для управления твиками (Ultimate, позже).** Запланирован отдельный Overlay для пользователей Ultimate для управления твиками; в build 50 он не реализован. См. пункт в списке ожиданий ниже.

## Ожидания Sileo-lite v2.0.0 (только roadmap)

Исходный список направлений по запросу пользователя. Часть пунктов уже реализована в 2.0.0 RC (см. [`CHANGELOG.md`](../CHANGELOG.md)); неподтверждённое live-тестами не считается готовым к публикации.

- [ ] Расширение списка поддерживаемых устройств: **A13–A20**, iOS **27.0–27.2.1**. Приложение не блокирует эти модели, но для Kernel R/W нужны подписанные профили каждого `machine/build`; в текущей среде их получить нельзя.
- [x] Приветственное меню при первом запуске — реализовано в build 37.
- [ ] Полная поддержка стандартных `.deb` из Cyanide.
- [x] **Developer Studio MVP (Ultimate Pro):** локальные проекты, дерево файлов, UTF-8 редактор, проверка manifest JSON и сборка `.deb` с Share sheet. Live preview, автоматическая установка и облачный backup пока не реализованы. См. [`DEVELOPER_STUDIO.md`](DEVELOPER_STUDIO.md).
- [ ] Проверка Tweak на respring или kernel panic **без его запуска**.
- [ ] **Overlay-твик для управления твиками (Ultimate, позже).** Для пользователей Ultimate запланирован отдельный Overlay-твик для управления твиками. В build 50 не реализован; добавлено в roadmap по запросу пользователя.
- [ ] Полный bugfix визуальной составляющей.
- [x] Safe Mode — аварийный запуск с отключением твиков и alert реализован; live-проверка сценария сбоя ещё нужна.
- [ ] Режим разработчика.
- [x] Перевод интерфейса на другие языки — добавлены 35 языковых ресурсов upstream Sileo; новые ключи Sileo-lite используют английский fallback до перевода.
- [ ] Расширение стандартного репозитория твиков.
- [x] Улучшение стабильности backend-составляющей: принудительный cleanup выключенных native-твиков, All Off по всем записям и сохранение отложенных значений ползунков при уходе с экрана/сворачивании. Нужна live-проверка на устройстве.
- [ ] Сборка `.deb` Tweak прямо в Sileo-lite (Debian Package). ~~`.ldeb` (Lite Debian Package)~~ вычеркнуто по решению пользователя: поддерживаем только `.deb`.
- [ ] Незначительные изменения визуальной части; возможный перенос некоторых меню.

## Уже сделано

### Текущая ветка после v1.3.0 (не выпущено)

- [x] **Все твики теперь доступны из «Пакетов».** В навигационной панели вкладки Packages появилась отдельная кнопка **All Off / All On** с текущим состоянием, подтверждением и тем же сценарием Runtime/ошибок, что у строки в Settings. Кнопка обновляется после смены состояния установленных пакетов.
- [x] **Акцент применяется сразу.** Устранена причина «до перезапуска»: `SileoThemeManager` теперь сначала обновляет window/appearance и видимые элементы, затем публикует theme notification. Рекурсивно обновляются tint не только navigation/tab bars и switch, но и кнопки/ячейки/иконки; `FeaturedBaseView` больше не держит старый сохранённый accent. Проверено сборкой, live-проверка ожидается.
- [x] **Корректное выключение.** `TweakRuntimeManager.stop` для старых native-визуалов вызывает принудительный cleanup, даже если JS-движок уже отсутствует или cleanup timed out; All Off проходит по всем persistent-твикам, включая уже помеченные выключенными, чтобы снять оставшиеся эффекты. Сборка успешна; live-проверка после разблокировки устройства.
- [x] **Состояние параметров.** `SileoConfigViewController` сбрасывает отложенное live-сохранение при уходе с экрана и при сворачивании приложения; значения слайдеров не теряются в окне 180 мс.
- [x] **Jinsb → `.deb`.** JSON-источники Jinsb поддерживаются как вход: inline `packages[].script`, per-package JSON (`file`), `tweaks[]` с `scriptURL`, `prefs` kinds включая `choice`. Перед проверкой и установкой скрипт упаковывается в настоящий `.deb` с `control`, `SileoLite/manifest.json` и `.js`; SHA JSON/script проверяется до упаковки. Для голого URL источника автоматически пробуются `repo.json` и `stable.json`. Установленные артефакты остаются только `.deb`.
- [x] **Native plugin ABI 1 — каркас (закрытый тест).** Добавлен `NativePluginHost`: один schema 2 `.dylib` в `SileoLite/Plugins/`, thin arm64/arm64e `MH_DYLIB`, `dlopen` только внутри процесса Sileo-lite, C-контракт `start`/`stop`/log/config и явный `mode: in-process`. Проверка пакета требует `type: native_plugin`, `files` SHA-256 и отсутствия других исполняемых файлов; security report помечает `native.unreviewed`. Плагин после установки/обновления выключен, RemoteCall не требует, входит в All On/Off и восстанавливается под failure guard. SpringBoard/SPTM-инъекция, MobileSubstrate-совместимость и code-signing bypass не реализованы; `dlclose` не вызывается, обновление библиотеки в том же процессе требует перезапуска. Проверено компиляцией test target (`build-for-testing`) и Release-сборкой build 40; тесты и live-загрузка `.dylib` на устройстве не запускались.
- [ ] **Порт готовых Cydia/MobileSubstrate-твиков.** Нужен отдельный слой реального перехватывания/загрузки в SpringBoard и совместимости API; текущий ABI 1 — только in-process плагины Sileo-lite. Не выдавать его за универсальную поддержку `.dylib`.
- [x] **MilkyWay Windows — закрытый эксперимент, не готов к использованию.** Добавлен RemoteCall-only оконный режим `com.hayaralv.demo.milkyway`: до четырёх реальных app scenes в SpringBoard UIWindows, drag за заголовок, кнопка `×`, scale/radius и список `bundleID|Имя`. Используется сценовый хостинг stagestrip и `CHMilkyWay` из Houdini27 (AGPL-3.0), адаптированный из MilkyWayReborn; jinsb/RLTweak с инъекцией кода не переносился. Заголовок опрашивается в фоне без хуков SpringBoard; на время окон включается беззвучный audio hold, который намеренно не даёт обычному teardown отключить RemoteCall/carrier. Это повышает риск background-сессии. Проверено `build-for-testing` и Release; live-тест окон не пройден, а последний unsafe-сценарий дал panic 80 (`sbflush`) и Safe Mode. Твик отложен пользователем; не включать в публичный репозиторий до отдельной стабилизации.
- [ ] **Полнота MilkyWay.** Нет long-press в app switcher, отдельного пикера приложений, resize/min/max и перехвата системных жестов; список приложений задаётся конфигом. Не выдавать текущую реализацию за полный MilkyWayReborn или Cydia-совместимый `.dylib`-твик.
- [x] **Порядок артефактов закрытого теста.** По указанию пользователя выпускаются только **unsigned IPA** в отдельную папку на рабочем столе; сборка не публикуется, не устанавливается на устройство автоматически и не анонсируется пользователям до полной стабильности. Номер следующей крупной версии не раскрывается.
- [x] **Welcome и языки.** Welcome-лист показывается один раз после первого успешного bootstrap (не поверх аварийного alert); добавлены 35 языковых `.lproj` из upstream Sileo с fallback на английский Base для новых ключей. Сборка проходит.
- [ ] **Ограничения Jinsb-совместимости.** Расширенные хуки (`hook` как реальное перехватывание, `always`, глобальный `filter`) пока не реализованы полностью: часть скриптов будет работать только частично или не запустится. Это следующий слой работы, не скрывается как «всё работает». Glass Island и ещё несколько портов требуют отсутствующих `sbh_*` методов (`sbh_applyClearGlass`, `sbh_removeGlass`, `sbh_hasGlass`); без нативного SpringBoard-слоя они не заработают.
- [x] **Build-гейт (`supportedBuilds`).** Установка блокируется в `PackageVerifier`, запуск — в `TweakRuntimeManager.start`/`runOnce`; capability `build-override` разрешает только warning-override. Добавлены `BuildGateTests`.
- [x] **Ultimate Access (RRC).** Показ UUID удалён. Лицензия привязана к установке; owner-лицензия встроена, импорт — в Settings → About. `build-override` и `developer-studio` уже применяются, `advanced-injection` и `premium-library` зарезервированы. Добавлены `UltimateAccessTests` и [`ULTIMATE_ACCESS.md`](ULTIMATE_ACCESS.md).
- [x] **Live Sandbox.** 45-секундный изолированный trial одного persistent-твика, автоотключение, проверка boot time/PID SpringBoard/health RemoteCall, сохранение результата и прерывание при уходе в фон. Добавлены `TrialSandboxTests` и `Docs/SANDBOX.md`. Live-проверка на устройстве не выполнялась.
- [x] **Порты 8 источников.** 57 записей → 45 уникальных `.deb`; публичный базовый репозиторий — **57 пакетов** (12 визуалов + 45 портов). Все порты имеют range-гейт `">=45"`, все скрипты проходят Esprima-разбор. Это порты упаковки/метаданных; live-совместимость 31 пакета с `hook` и 5 с `always` не подтверждена. См. `Docs/PORTED_TWEAKS.md`.
- [x] **Build 45 live-установка.** Подписанный Debug build 45 установлен на iPhone 14 Pro после `state=suspended`/`runtimeActive=false`; запуск 2.0.0 (45), auto-start Runtime, self-check и background teardown подтверждены логами. Panic-счётчик — 80; Live Sandbox, 45 портов и MilkyWay live не проверялись.
- [x] **Публикация базового репозитория.** `gh-pages` обновлён до 57 пакетов (12 визуалов + 45 портов); Cylinder 2.0.0 имеет range-гейт `">=49"`, прежние 45 портов и SpringBoard Layout/Floating Dock/MilkyWay — `">=45"`. Публичный `main` переписан в documentation-only; исходники/бэкап/бинарные тестовые пакеты и ветка `backup/build16-before-tabbar-fix` удалены. Старый v1.3.0 не проверяет `supportedBuilds` и range-семантику: новые пакеты на него ставить нельзя.
- [x] **RC3: интерактивные JS-оверлеи в фоне.** Manifest `"background": "hold"` удерживает процесс и RemoteCall через именованный audio-hold; `backgroundHold(false)` из JS сначала безопасно приостанавливает RemoteCall/carrier, затем отпускает аудиосессию. `AudioKeepAlive` переведён на именованных владельцев, MilkyWay использует отдельный owner. Live-проверка build 47 подтвердила движение JS-оверлея после ухода в фон, сохранение движка при возврате, cleanup/`RemoteCall suspended for background` при выключении и при JS-релизе в фоне. Подробно — [`TWEAK_AUTHORING.md`](TWEAK_AUTHORING.md).
- [x] **RRC: build ranges.** `supportedBuilds` поддерживает сравнения и диапазоны; библиотека переведена с жёсткого списка на `">=45"`. JITGlassUI 2.1.0 устанавливается и доходит до READY через low-level RemoteCall bridge. Настоящий SpringBoard/SPTM-загрузчик и Jinsb assembly-runtime всё ещё не входят в продукт.
- [x] **Build 49: Cylinder 2.0.0, Safe Mode candidates, integrity guard, DEV-вкладка.** Полный движок ios-cylinder/Jinsb (cylinder.m, recorder, Lua 5.5.1, 74-записный script bundle) встроен в target; 71 эффект доступен из пакета `com.hayaralv.demo.cylinder` (build `>=49`). RemoteCall-установка Core Animation/UIUpdateLink, без инъекции в SpringBoard; live проверены Cube и Lua `ViktorX11/Turn`. Safe Mode показывает последнюю операцию и до 12 недавних candidates (не доказательство причины; старые записи не переписываются). `AppIntegrityGuard` (PT_DENY_ATTACH, проверка трассировки/образов/путей, revoke paid capabilities) и симуляция tamper live проверены. Вкладка **Develop** появляется только при Developer Mode + capability `developer-studio`, вкладка скрывается при tamper; Settings-вход сохранён. `build-for-testing` успешен; на устройстве 121 тест, 13 opt-in live пропущены, 0 падений. Live build 49: 79 panic-файлов (77 panic-full), новых после build 49 нет. Полная совместимость Jinsb `hook`/`always`/`filter` и in-SpringBoard driver (auto-reapply) остаётся открытой.
- [ ] **A13–A20.** Приложение не ограничивает машины по списку, но фактический Kernel R/W требует подписанный профиль конкретного `machine/build`. В текущей среде сервер профилей недоступен (NXDOMAIN), профилей для A13–A20 нет; подделывать поддержку нельзя. Нужны подписанные upstream-профили и проверка на устройствах.
- [x] **Аварийный запуск после сбоя Runtime.** `RuntimeFailureGuard` до опасных операций пишет `failure-state.json` (boot time, состояние сессии, операция, подозреваемый твик, включённые persistent-твики). На следующем запуске изменение boot time при активном Runtime определяется как panic/принудительная перезагрузка, а неожиданное завершение процесса в состоянии `running` при том же boot time — как вероятный respring/crash. При срабатывании все включённые твики отключаются, auto-start Runtime и автоматическая чистка пакетов пропускаются, пользователю показывается причина, подозреваемый и число отключённых твиков. Штатный background (`suspended`) и явный `cleanExit` сбоем не считаются. Build 49 добавляет до 12 недавних кандидатов отдельно от последней операции и явную оговорку в alert, что это не доказательство причины; журнал CleanLock, ошибочно списанный на SBLayout, задним числом не переписывается. Ограничение: уже применённые native-эффекты могут оставаться до respring; respring в штатном background по boot time не отличить от нормального возврата. Проверено компиляцией и unit-тестами guard; live-проверка аварийного сценария на устройстве ещё не выполнена.
- [x] **All Tweaks on/off с подтверждением.** В **Settings → Sileo-lite** добавлена строка управления всеми установленными persistent JS-твиками. Disable All работает и при нездоровом RemoteCall: сохраняет `enabled=false`, а native cleanup откладывает; Enable All требует живого Runtime, проводит каждый пакет через общий health-check и показывает частичные ошибки. Массовое действие не запускает эффекты само после сбоя.
- [x] **Акцентная подсветка сразу после выбора.** `SileoThemeManager` при смене tint обновляет `window.tintColor`, видимые `UINavigationBar`/`UITabBar` со старым акцентом и `UISwitch.onTintColor`, сохраняя намеренно заданные цвета (например, белую панель Package Details). Нужна визуальная проверка на устройстве.
- [x] **Целочисленные параметры.** `ConfigFieldType.integer` поддержан в manifest, inline `prefs[]`, `@param integer`, `pref()` и sandbox: дробные значения (`5.33`, `6.78`) отклоняются/не парсятся, `PackageManager.setConfiguration` возвращает явную ошибку, а UI использует числовую клавиатуру. В тестах добавлены `FailureGuardTests` для дробного ввода, `@param integer` и inline prefs.
- [x] **SpringBoard Layout — девятый визуальный пакет.** Добавлены native bridge `sileo_sb_layout_apply/_stop` поверх Cyanide `CHSBCustomizer`, allowlist/анализ/mock-sandbox и cleanup с восстановлением Dock 4 + сетки 4×6 + подписей. Пакет `com.hayaralv.demo.sblayout` опубликован с build-гейтом 45; live-проверка native apply/restore ещё не выполнена.
- [x] **Floating Dock — десятый визуальный пакет (экспериментальный).** Добавлены bridge `sileo_floating_dock_apply/_stop` поверх уже включённого в target `CHFloatingDock.m`, опции `showRecent`/`showLibrary`, `floating-dock` permission, mock-sandbox, pending cleanup и force-stop в `AppModel`. Пакет `com.hayaralv.demo.floatingdock` опубликован с build-гейтом 45; live apply/cleanup ещё не выполнены. Путь инвазивнее SBCustomizer (патчит capability gates и App Library), поэтому помечен experimental и требует отдельной безопасной проверки.
- [x] **Документация.** `TWEAK_AUTHORING.md` обновлён по `integer`, аварийному запуску, массовому переключению, native plugin ABI 1 и SBCustomizer bridge; добавлены `NATIVE_PLUGINS.md`, C-заголовок, пример и записи в roadmap. Публичные README/docs и сайт обновлены 2027-01-01.
- [x] **MinePlayer16/Lightsaber удалены из стандартного репозитория.** Удалены пять исходников (`CyanideHideDock`, `CyanideDockColor`, `CyanideHideSearchPill`, `CyanideFloatingIcons`, `CyanideDumpViews`) и их записи в `Tools/build_library_site.py`; локальный `site/` пересобран на **10** визуалов. Live GitHub Pages обновлён отдельной публикацией `gh-pages`: там теперь **8** визуалов, совместимых с публичным v1.3.0; SBLayout/FloatingDock не публиковались, потому что их native bridges появились только в build 35/36. Все пять удалённых `.deb` и строк отдают 404/удалены из `Packages` и `library.json`. Установленные ранее копии этих пакетов не удаляются автоматически. Jinsb-источники и баг выключения вынесены в раздел 9 ниже.
- [x] **Build 35 установлен без `xcodebuild test`.** В момент установки Sileo-lite не был запущен; прямое обновление same-team bundle `HayaraLV.Sileo-lite` прошло без respring: SpringBoard остался PID 37. Новый процесс (build 35, 1.3.0) запустился, показал `enabledTweakIDs=[]`, auto-start Runtime и native force-stop выключенных визуалов; затем приложение безопасно ушло в фон через Settings, лог подтвердил `RemoteCall suspended for background`, `failure-state.json` — `state=suspended`. В `systemCrashLogs` **79** panic-файлов, последний — 2027-01-01 04:48:17; новых после установки/запуска нет.
- [x] **Пользовательская проверка build 35.** После нашей установки вручную включались AniTime, Island Glow и Status Bar Colors; последний был выключен, приложение ушло в фон, RemoteCall — `suspended`. Это подтверждает, что новые механизмы не включают твики сами: enabled-флаги появились только после действий в UI. Panic-счётчик остался 79, SpringBoard PID 37.
- [x] **Build 36 (Floating Dock) собран, установлен и запущен.** Same-team Debug build 36 установлен, когда процесс Sileo-lite отсутствовал и RemoteCall не был активен; SpringBoard остался PID 37, panic-файлов 79, новых нет. Затем build 36 запустился: `failure-state.json` показывает `appBuild=36`, `state=running`, восстановлены вручную включённые AniTime и Island Glow; лог подтвердил их native apply. Данные и 4 установленных пакета не удалялись. Floating Dock source и `.deb` собраны, но сам пакет не устанавливался и native apply/cleanup на устройстве не проверялись.
- [ ] **Live-проверка новых UI/safety-сценариев.** Отдельно подтвердить на устройстве: аварийный alert после реального или контролируемого сбоя, All Tweaks on/off с подтверждением, немедленную смену акцента, SBLayout apply/restore и Floating Dock apply/cleanup. Не использовать `xcodebuild test` при активном Runtime; для этого нужен отдельный безопасный прогон.
- [ ] **Релиз 2.0.0.** RRC build 49 — device-only; тег и IPA не публиковались. Добавлены build ranges, Ultimate Access, Developer Studio, полноценный Cylinder, Safe Mode candidates, AppIntegrityGuard и DEV-вкладка; live-проверка RRC на устройстве — по чеклисту `TESTING.md`. Перед публичным релизом: live 45 портов, MilkyWay, Sandbox, SpringBoard Layout/Floating Dock, полный аудит кнопок, миграция старых лицензий, полная Jinsb-совместимость и защита платных функций.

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
- [x] **Build 15: Featured с удалённым контентом.** Первая вкладка заполняется из `site/featured.json` (main, raw) без обновления IPA: баннеры, объявления, карточки репозиториев, избранные твики, кнопки `openSources`/`openPackages`/URL. Исправлен lookup классов под модуль `Sileo_lite`, удалён внешний canister-фид, добавлен fallback кеша. Первый запуск выявил nil-tint crash, исправлен; после пересборки на iPhone 14 Pro `Featured feed rendered :: remote=yes`, новых crash/panic нет (`panic-full` — 61). Формат/редактирование — в [`site/featured.json`](../site/featured.json).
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
- [x] **Восемь визуалов в репозитории (build 13):** Gravity 2.0.1, Snow 1.0.0, Icon Shapes 1.1.0, Sileo Orbit 1.1.0, AniTime 1.0.0, Status Clock 1.0.0, Status Bar Colors 1.0.0, Island Glow 1.0.0. One-shot Open Settings/Open Safari, Lumen/Aurora fixtures и демо Icon Bounce/Cylinder выведены из поставки и публикации; их установленные пакеты удаляются автоматически. В build 28 добавлены Hide Dock, Dock Color, Hide Search Pill, Floating Icons и Dump Views; Hide Home Bar не публикуется из-за заблокированного `dz_zero_system_file_page`. Позднее (build 49) библиотека расширена до 57 пакетов, включая SpringBoard Layout, Floating Dock, MilkyWay и полный Cylinder; актуальный состав — в разделе выше.

### Библиотека

- [x] GitHub Pages: [hayaralv.github.io/Sileo-lite/](https://hayaralv.github.io/Sileo-lite/).
- [x] `site/library.json` с восемью исходными визуалами; `site/welcome.json` для приветствия с заявленной поддержкой iOS 27.0–27.2.1. В текущей ветке добавлены SpringBoard Layout, Floating Dock и MilkyWay, а пять пакетов прежнего JS-набора удалены из стандартной библиотеки. Позже, к build 49, библиотека опубликована в составе 57 пакетов (12 визуалов + 45 портов); актуальный состав — в разделе выше.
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

- [ ] **Realtime-применение параметров при перетаскивании ползунков.** Для JS-твиков с `onPrefs` живое обновление уже работает (см. `TWEAK_AUTHORING.md`); для native-визуалов без callback нужно исправить обновление видимой строки в `SileoConfigViewController` и добавить preview без полного teardown. Для SBLayout live-изменение размеров проверяется отдельно.
- [ ] **Задержка 5 секунд между применениями** (отложено пользователем). Чтобы избежать внезапных kernel panic при частых применениях, между каждым `saveConfiguration` нужно делать паузу в 5 секунд.
- [ ] **Анимационный «всплеск» при включении твика** (отложено пользователем). В первые миллисекунды виден эффект/загрузка всех элементов, затем остаётся только выбранный; нужно убрать промежуточное состояние/повторный запуск.
- [ ] **Картинки твиков из repo** (отложено пользователем). Добавить парсинг screenshot/icon URL из `Packages`/`library.json` и показ в карточке пакета.

- accent/color tweaks для SpringBoard (подсветка иконок/dock) с `on_cleanup`;
- скрытие/изменение подписей, размеров иконок, blur/alpha/depth;
- [x] **SpringBoard Layout (источник, не выпущен):** число иконок Dock 4–7, сетка 3–7 × 4–8, скрытие подписей через Cyanide SBCustomizer; `integer`-валидация не пропускает `5.33`/`6.78`, stop восстанавливает Dock 4, 4×6 и подписи. Нужна live-проверка перед публикацией.
- [x] **Floating Dock (экспериментальный источник, не выпущен):** iPad-style Dock на iPhone через native Cyanide `CHFloatingDock`; опции recent/App Library, `background: persist`, cleanup/pending cleanup/force-stop. Нужна live-проверка на iOS 27.2.1 перед публикацией.
- [ ] Дополнительные визуалы из внешних ссылок пользователя: в истории текущей задачи ссылки не найдены, поэтому выбран native SBCustomizer. Уточнить список и приоритеты перед следующим портом.
- расширение Gravity (наклон, сила shake) после стресс-тестов.

Критерий готовности каждого: `.deb` с manifest, `activation` и config; `on_cleanup` возвращает исходное состояние; обычные unit-тесты; opt-in live-тест на iPhone; запись в `site/library.json`; отсутствие новых panic в `systemCrashLogs`.

### 3. Lifecycle и стабильность

- [x] Подтверждённый respring → завершение приложения → проверка отсутствия panic: выполнено destructive live-тестом; сам WebKit respring payload остаётся best-effort и требует ручного повтора через UI.
- [ ] Прогон нескольких background/foreground циклов подряд с Gravity и Sileo Orbit.
- [ ] **sbflush при forceful kill/замене при активном RemoteCall:** в логах уже несколько `sbflush` (22:18 и 22:52 — принудительное завершение, 10:19 build 14 — повторная test-установка поверх живых твиков, а также test-установки перед v1.3.0 и unsafe-установка build 44 2027-01-01 15:05 при вновь активном RemoteCall); в `systemCrashLogs` на 2027-01-01 — **78** файлов `panic-*`, включая **76** `panic-full`, последний файл 15:05:49. После live-тестов build 47 новых нет. Добавлен suspend на `willResignActive`, но нужен отдельный безопасный стресс-сценарий: активный RemoteCall → штатный app switcher → kill, затем проверка очистки сокета. Прямой SIGKILL/замена приложения без callback гарантировать нельзя. `xcodebuild test` поверх активного Runtime запрещён.
- [x] Повторный аудит lifecycle-путей respring/terminate/background (build 10) не выявил нового небезопасного пути; исправления build 9 (идемпотентный suspend, ранний `willResignActive`, preflight без повторного `ds_run`, retry connect, stack-overflow fix) сохранены. Force-kill без callback остаётся известным ограничением.
- [ ] Автоматическая проверка `systemCrashLogs` после тестового прогона.
- [x] **Аварийный запуск после незавершённого Runtime/teardown:** при следующем старте показывать причину, подозреваемый твик и отключать все твики до auto-start. Реализовано `RuntimeFailureGuard` и alert; live-сценарий ещё не проверен.
- [ ] Диагностический экран последнего сбоя в Settings/Logs с полным `RuntimeFailureReport` и кнопкой «показать файл журнала».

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
- [x] ~~**Миграция собственного формата Sileo-lite с `.deb` на `.ldeb` (отложено).**~~ **Отменено пользователем:** остаёмся только на `.deb`; `.ldeb` вычеркнут, но запись сохранена для истории. Собственные manifest-пакеты и Cyanide-совместимые твики продолжают использовать `.deb`.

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

- [ ] ~~**Переход к стандартным deb-твикам без собственной структуры Sileo-lite.**~~ Отменено: только `.deb`, без ~~`.ldeb`~~.
- [ ] ~~**Напоминание: обновить инструкции для разработчиков при переходе на `.ldeb`.**~~ Не актуально: формат остаётся `.deb`.

### 9. Jinsb-источники и корректное выключение твиков

Статус: **частично реализовано**. Входные JSON-форматы Jinsb упаковываются в `.deb`, голые URL источников находят `repo.json`/`stable.json`, а выключение получило принудительный native cleanup. Реальные хуки и live-проверка ещё впереди; 45 портов опубликованы в базовом репозитории 2027-01-01 с build-гейтом 45.

- [x] **Не все твики корректно выключались.** `TweakRuntimeManager.stop` получил native fallback даже без JS-движка/после 4-секундного таймаута; All Off проходит по всем persistent-записям; значения ползунков сбрасываются при уходе с экрана и сворачивании. Live-проверка на устройстве ожидается.
- [x] **Поддержка форматов Jinsb-репозиториев.** Inline `packages[].script`, per-package JSON (`file`), `tweaks[]` с `scriptURL`, `prefs` kinds включая `choice`, SHA-проверка исходных данных, root fallback `repo.json`/`stable.json`, упаковка в реальный `.deb` до verifier/install. Код инструмента 34306/jinsb не переносился.
- [ ] **Полная совместимость API Jinsb.** `always()` и глобальный `filter()` пока не имеют полноценной native-реализации, а `hook()` остаётся polling-адаптером. Скрипты, которым нужно настоящее перехватывание методов, могут работать частично. Это главный оставшийся слой для «всё работает».
- [ ] **Точечная адаптация в стандартный репозиторий.** Добавлять проверенные твики из перечисленных источников, сохраняя авторство/лицензии и проверяя каждый скрипт `SecurityAnalyzer` и mock-песочницей. Ссылки, присланные пользователем:
  - `repo.ya-ebal.mom` — LumiRepo (per-package JSON; в частности FlexClock, Gravity, Icon Shapes, Island Glow, LineageQS, Snow & Rain, iPad Dock);
  - `https://nexiumdevv.github.io/nexium-repo/` — Nexium Tweaks;
  - `https://raw.githubusercontent.com/iosfreeM/Reposss/main/mtech-newyear-v4.json` — Mtech Source (inline scripts);
  - `https://xnucade.github.io/springboard-accents` — SpringBoard Accents;
  - `https://jond-ie.github.io/jinsb-repo` — Jond_ie (15 per-package JSON);
  - `https://loberjailed.github.io/Lober26-Source/` — Lober26 Community (`stable.json`, 5 пакетов);
  - `https://noahlittle.net/cyanide/repotweaks.json` — Ginsu Tweaks (`tweaks[]` + `scriptURL`);
  - `https://raw.githubusercontent.com/rAze-ux/dynamic/main/repo.json` — Island Source.
- [x] **Формат Jinsb.** Inline-скрипты, per-package JSON и готовые `.deb` разбираются; `prefs` (`choice`, `note`, `slider`, `switch`) нормализуются. Пакеты с `script`/`prefs` упаковываются в `.deb` с manifest и control. Остаются проверка дублей ID/конфликтов и live-тесты.
- [x] **Инструмент-справка.** `https://github.com/34306/jinsb` изучен только как описание форматов; его код **не переносился**.
- [ ] **Публикация после проверки.** Только после безопасной live-проверки каждого пакета добавлять его в стандартный репозиторий и обновлять `site/library.json`, `Packages`, welcome и README.

## Явно вне scope сейчас

- Native dylib/SpringBoard extensions и MobileSubstrate.
- Maintainer scripts (`preinst`/`postinst`/`prerm`/`postrm`).
- Автоматический respring/reboot или автоматический kernel exploit при запуске.
- Гарантия безопасности сторонних твиков: статический анализ и mock sandbox — оценка риска, не антивирус.
