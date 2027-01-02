# Classic Sileo UI

`Sileo-liteClassic` собирает оригинальный интерфейс Sileo из `Sileo-lite/Sources/Sileo/UI` с текущими Core, SileoCompat, движком и настройками Sileo-lite. Модуль цели — `Sileo`, поэтому оригинальные storyboard/xib загружаются без переименования. Settings Classic содержит функции Sileo-lite (**Runtime**, лицензия, логи, очередь, **Developer Studio**), а вкладки и оформление Classic остаются оригинальными.

## Переключение

- Reborn: **Settings → About → Classic Sileo UI**.
- Classic: **Settings → About → Switch to Reborn UI**.
- Схемы: `sileolite-reborn://switch` и `sileolite-classic://switch`. Если companion не установлен, приложение показывает объяснение и не пытается открыть пустую схему.

Обе версии остаются отдельными приложениями: их UI используют одно имя Swift/Objective-C модуля `Sileo` и одинаковые имена классов, поэтому объединить их в одном процессе без массового переименования runtime-классов и storyboard нельзя. Строка в настройках — реальный переключатель между двумя установленными приложениями. Для работы установите обе сборки: `Sileo-lite` и `Sileo-lite Classic`.

## Вкладки Classic

- **News/New** остаётся на месте: Classic-хост не вызывает `removeNewsTab`.
- **Develop/DEV** не добавляется: Classic удаляет вкладку с тегом Developer Studio, а Reborn-наблюдатели не обновляют Classic. Настройки Developer Studio в Settings не удалялись.
- **Первая вкладка Featured полностью оригинальная:** как в Sileo, она читает `StoreURL("featured-<device>.json")` с `https://featuredpage.getsileo.app/`. Наш `featured.json` в Classic не используется.
- Вкладка News читает наш `new.json`; экран Sileo Team использует локальный `SileoCredits` и наши ссылки. Reborn-поведение при этом не изменилось.

## Настройка твиков

В `Settings → Runtime` Classic добавлена строка **Tweaks**. Она открывает `SileoLiteClassicTweaksListViewController` со списком установленных JS- и native-plugin твиков; нажатие открывает общий `SileoLitePackageOptionsController` (включение, **Configure Parameters**, сохранение/сброс, проверка и Live Sandbox). Это изменение сделано только в Classic-файле Settings; Reborn-версия и оригинальные вкладки Classic не изменены.

Статус: Debug и Release Classic 2.3.7 собираются с этим экраном. Live-обход `Settings → Runtime → Tweaks` на iPhone 14 Pro ещё не завершён.

## Liquid Glass

В `Info-Classic.plist` установлено `UIDesignRequiresCompatibility = true`. Проект собирается с SDK 26.5, поэтому opt-out действует; Reborn этот ключ не получает. В собранном `Sileo-liteClassic.app` ключ проверен. На iPhone 14 Pro build 63 установлен и запущен: DEBUG-probe подтвердил `designCompatibility=true` и вкладки `Избранные|Новые|Источники|Пакеты|Поиск` без Develop; News загрузил наши GitHub-ссылки. Визуальный скриншот Liquid Glass не автоматизирован — ключ opt-out загружен и действует.

## Plan и функции

Оба приложения входят в общую Keychain access group `VFGLP57Q4B.com.hayaralv.sileolite.shared`. После того как Reborn принял валидный план, он сохраняет подтверждённый device-identity и токен; Classic проверяет подпись, срок и привязку тем же кодом. На iPhone 14 Pro Classic показал `Ultimate Owner; build-override,advanced-injection,developer-studio,premium-library`.

Проверено переключение в обе стороны:

- Reborn: `host=HayaraLV.Sileo-lite`, `target=hayara.sileolitetest`, `installed=true`, `opened=true`.
- Classic стартовал и записал `Ultimate license checked | Ultimate Owner; ...`.
- Classic: `host=hayara.sileolitetest`, `target=HayaraLV.Sileo-lite`, `opened=true`.
- Reborn снова стартовал с тем же планом.

**Ограничение:** контейнеры данных остаются разными. Установленные `.deb`, источники, настройки и включённые твики не копируются между приложениями автоматически; для общего контейнера нужна App Group и миграция хранилищ. Функции Settings и Plan сохранены, но пользовательские данные синхронизируются не полностью.

Локальные сборки **2.3.7 (build 67)**: `Sileo-lite-v2.3.7-build67-Reborn-Tester-unsigned.ipa` и `Sileo-lite-Classic-v2.3.7-build67-unsigned.ipa`. Signed Debug Reborn 2.3.7 установлен на iPhone 14 Pro и использован для live-проверок MilkyWay/Solarium; signed Debug Classic 2.3.7 собран, но новый Settings-экран ещё не проверялся на устройстве. IPA не подписаны: при самостоятельном подписывании сохраните entitlement `keychain-access-groups`.
