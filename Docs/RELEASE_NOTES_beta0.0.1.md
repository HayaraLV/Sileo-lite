# Sileo-lite beta0.0.1 (build 2) — экспериментальная сборка

> **НЕ ПРИГОДНА К ИСПОЛЬЗОВАНИЮ.** Это ранняя beta для разработки и тестирования. Приложенный IPA не подписан и не устанавливается обычным способом на заблокированный iPhone. Kernel R/W, RemoteCall и JS-твики могут перезапустить SpringBoard, вызвать kernel panic или потерю данных. Не устанавливайте на основное устройство.

## Что добавлено

- **Исправлен lifecycle kernel panic.** Перед respring и завершением приложения теперь выполняются остановка твиков с `on_cleanup`, destruction RemoteCall и `ds_fini()`; при background — `ds_suspend_carrier()` и повторный подъём carrier через `ds_resume_carrier()` без повторного `ds_run()`. Приложение больше не оставляет synthetic SpringBoard worker/socket carrier при закрытии.
- **Runtime** заменяет News и содержит только три секции: Installed JS Tweaks, Kernel R/W & RemoteCall и Bundled Demo Tweaks. Dev-инструменты (System Console, Logs, Security & Install Policy) перенесены в **Settings → Sileo-lite**. Detail-текст статусов использует полный `.sileoLabel` и читается на фоне.
- **Один твик — два режима.** `activation: persistent` показывает switch и держит JSContext; `activation: action` показывает кнопку **Run**, исполняет скрипт один раз и сразу уничтожает engine. В manifest добавлен общий `on_cleanup(function)` для восстановления изменений.
- **Gravity — реальный визуальный твик.** Встроенный `Demo: Gravity` 1.0.0 использует проверенный upstream `CHGravityLite` через новый native bridge `sileo_gravity_*` и применяет настоящие physics behaviors к иконкам SpringBoard. Runtime показывает switch и sliders (magnitude, bounce, friction, resistance, angular resistance), а `on_cleanup` возвращает иконки при выключении.
- **One-shot демо 1.2.0:** **Demo: Open Settings** и **Demo: Open Safari** используют SpringBoard `UIApplication.openURL:options:completionHandler:`. Их URL меняется через конфигурацию.
- **Generic Change.** Карточка любого установленного пакета с непустым `config` получает кнопку **Change**; цветовые поля редактируются системным `UIColorWell`, остальные — существующими toggles/sliders/text/pickers. Это работает для будущих твиков, не только для демо.
- **Библиотека GitHub Pages:** [hayaralv.github.io/Sileo-lite/](https://hayaralv.github.io/Sileo-lite/) — каталог `library.json`, welcome-текст, `.deb` и Debian-style репозиторий `repo/`. Сейчас опубликованы Gravity, Open Settings, Open Safari и два безопасных тестовых fixture-пакета. Индекс пересобирается `Tools/build_library_site.py`; намеренно опасные/повреждённые fixtures сайт не публикует.
- **Welcome-экран.** При холодном запуске приложение получает приветствие и список пакетов с GitHub Pages и показывает их; без сети работает локальный fallback. Welcome ничего не устанавливает и не запускает kernel.
- **Документация:** создание/сборка/использование JS-твиков, activation/on_cleanup, Gravity bridge, config/цвета, публикация в библиотеку и [`Docs/ROADMAP.md`](../Docs/ROADMAP.md), включая отложенный in-app JS→deb builder.
- Локальный импорт `.deb` из Files/Documents/AirDrop/Share с SHA-256, manifest, статическим анализом, mock-песочницей и транзакцией с backup/rollback. Локальные благодарности больше не запрашивают `sileo-team.json`.

## Что реально проверено

- Debug-сборка подписана, установлена и запущена на iPhone 14 Pro, iOS 27.2.1 (24B156).
- Финальный обычный прогон: `TEST SUCCEEDED`, **44 выполнено, 5 live пропущено, 39 прошло, 0 падений**. Live-тесты запускаются только с `TEST_RUNNER_SILEO_LIVE_TWEAK_DEMO=1`.
- Live-подтверждены реальные `ds_run()`/libkrw (`selftest rc=0`), RemoteCall-сессия SpringBoard, исполнение JavaScript в SpringBoard, запуск `MobileSafari.app/MobileSafari` через `UIApplication.openURL:options:completionHandler:`.
- **Gravity live:** 9 Home Screen иконок, установка physics behaviors, затем штатный `on_cleanup` → `sileo_gravity_stop` и восстановление 9 иконок до teardown.
- **Background/foreground:** carrier suspend, RemoteCall destroy, затем `ds_resume_carrier` (`rc=0`) и пересоздание RemoteCall без повторного `ds_run()`.
- **Реальный background + SIGKILL без respring:** Safari вывел приложение в фон; в логах `Application entered background; suspending runtime carrier` и `RemoteCall suspended for background`. После SIGKILL приложения SpringBoard остался PID 625, устройство осталось booted, количество `panic-full-*` не изменилось.
- **Реальный respring:** тестовый хост выполнил полный teardown (`lifecycle teardown (respring)`, `RemoteCall and kernel context torn down`) и показал WebKit payload; SpringBoard перезапустился с PID 37 на 625, приложение после respring завершилось. Новых `panic-full-*` нет: их по-прежнему 57 (самый свежий файл 04:56). Сам respring payload остаётся best-effort и зависит от SpringBoard.
- Welcome на устройстве загрузил с сайта **5 пакетов** (`Welcome library loaded`), сайт и `repo/Packages` отдают HTTP 200, SHA-256 скачанного Gravity совпал с `library.json`.
- Локальные импорты LumenCore и AuroraAccent ранее завершились `Transaction committed`. Интерактивная визуальная проверка через iPhone Mirroring невозможна на этом Hackintosh; UI проверялся по логам, сборкой, тестами и unit-вёрсткой.

## Известные ограничения

- **Unsigned IPA** — релизный артефакт не подписан. Для запуска нужна ваша подпись/переподпись; обычная установка невозможна. Это причина пометки «НЕ ПРИГОДНА К ИСПОЛЬЗОВАНИЮ».
- Gravity использует iOS 27 snapshot path upstream и физически двигает иконки; при сбое SpringBoard/устройства он может оставить иконки смещёнными до respring. Штатный cleanup и teardown проверены live, но визуальный эффект не наблюдался глазами.
- **App-Prefs URL** для Settings может измениться между сборками iOS; URL настраивается. Демо Safari использует обычный HTTPS URL.
- **SpringBoard alert:** создание `UIAlertController` из SpringBoard через текущий JS-мост нестабильно; такое демо удалено.
- Поддерживаются только Sileo-lite-совместимые `.deb` с `SileoLite/manifest.json`: JavaScript, resource и configuration. MobileSubstrate dylib, native libraries и SpringBoard extensions не поддерживаются. XZ/zstd не поддерживаются, maintainer scripts не выполняются.
- In-app JS→deb builder пока отсутствует и вынесен в roadmap. Сейчас сборка идёт через `Tools/build_sileolite_deb.py`.
- Kernel R/W и RemoteCall не запускаются автоматически; для реального использования нужен подходящий подписанный профиль и ваше подтверждение.

## Проверочная сборка

```sh
xcodebuild -project Sileo-lite.xcodeproj -scheme Sileo-lite -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath /tmp/SileoLiteReleaseDerived \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
```

Артефакт релиза: `Sileo-lite-beta0.0.1-unsigned.ipa` (CFBundleShortVersionString 0.0.1, CFBundleVersion 2).

SHA-256 IPA: `7f45cee505045daad560324efa22bb0c5bc75a1f40acf025117a6efd7e89c59e`
