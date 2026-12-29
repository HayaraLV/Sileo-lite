# Sileo-lite beta0.0.1 (build 6) — экспериментальная сборка

> **НЕ ПРИГОДНА К ИСПОЛЬЗОВАНИЮ.** Это ранняя beta для разработки и тестирования. Приложенный IPA не подписан и не устанавливается обычным способом на заблокированный iPhone. Kernel R/W, RemoteCall и JS-твики могут перезапустить SpringBoard, вызвать kernel panic или потерю данных. Не устанавливайте на основное устройство.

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
- Финальный обычный прогон: `TEST SUCCEEDED`, **48 выполнено, 7 live пропущено, 41 прошло, 0 падений**. Live-тесты запускаются только с `TEST_RUNNER_SILEO_LIVE_TWEAK_DEMO=1`.
- Live Sileo Orbit: `sileo_icon_orbit_apply -> ok: Sileo Orbit applied...` → `LIVE_ORBIT_APPLY=true`; после паузы `sileo_icon_orbit_stop -> ok: Sileo Orbit removed.` → `LIVE_ORBIT_STOP=true`.
- Live visibility: Gravity 2.0.0, Snow, Icon Shapes, Icon Bounce, Cylinder и Sileo Orbit по очереди применились и снялись через JS bridge.
- Live persistence: Gravity и Sileo Orbit пережили `RemoteCallBridge.suspendForBackground()` без cleanup; после foreground RemoteCall пересоздался, затем `engine.stop` вызвал оба cleanup.
- Live на устройстве после build 6: автоматически удалены 4 retired test packages (`opensafari`, `openapp`, `fixtures.aurora`, `fixtures.library`), обновлены pin/каталог/welcome до 6, `Packages` загрузил 6, лог показал `Built-in library index re-pinned`, а `lastError` источника стал `None`.
- Ранее подтверждены: `ds_run()`/libkrw (`selftest rc=0`), RemoteCall/SpringBoard, `UIApplication.openURL:options:completionHandler:` → MobileSafari, настоящий respring (SpringBoard PID 37→625, teardown до payload), OS background + SIGKILL без новых `panic-full-*`.
- Публичная библиотека: `library.json` и `repo/Packages` содержат 6 пакетов, `DemoSileoOrbit-1.0.0.deb` доступен по HTTPS, удалённые Open Safari/Lumen отдают 404.
- В Debug есть только хуки `SILEO_DEBUG_SHOW_PACKAGES=1`, `SILEO_DEBUG_REFRESH_SOURCES=1` и `SILEO_DEBUG_AUTOSTART_RUNTIME=1`. В Release они отсутствуют; IPA не содержит `.deb` (проверено `unzip -l`, 0 файлов).

## Известные ограничения

- **Unsigned IPA** — обычная установка невозможна; нужна ваша подпись/переподпись. Релиз помечен prerelease и предупреждением «НЕ ПРИГОДНА К ИСПОЛЬЗОВАНИЮ».
- **Визуальный осмотр глазами** недоступен на этом Hackintosh (iPhone Mirroring нет). Применение Sileo Orbit подтверждено native-логами и live-тестом, но не скриншотом/записью экрана.
- **Force kill.** `on_cleanup` не выполняется, если приложение убито из app switcher; native-эффект может остаться до respring. При respring/terminate cleanup выполняется.
- **Очередь установки (UI, отложено).** После нажатия «Очередь»/«Изменить» оригинальный downloads-popup на iOS 27 может показать белую плашку на весь экран с обрезанной синей кнопкой внизу. Это [`ROADMAP.md`](../Docs/ROADMAP.md), раздел 3a. Логика Confirm/Install/Replace исправлена и покрыта тестами, но визуальный popup не переделывался по просьбе пользователя.
- **Trust.** Встроенная библиотека не подписана Ed25519; после HTTPS-pin она Trusted, но origin не подтверждён криптографически. Пользовательский источник при смене digest без подписи становится Unknown; локальный `.deb` всегда Unknown и требует подтверждения.
- **Старый Gravity.** Установленный Gravity 1.0.0 не удаляется автоматически, потому что его ID и версия 2.0.0 всё ещё публикуются: в Packages он остаётся доступным обновлением. Retired-пакеты, которых больше нет в каталоге, удаляются.
- In-app JS→deb builder пока отсутствует и вынесен в [`ROADMAP.md`](../Docs/ROADMAP.md). Native libraries/SpringBoard extensions, XZ/zstd и maintainer scripts не поддерживаются. CoreMotion-режимы `tilt`/`shake` зависят от состояния SpringBoard.
- Конфликтующие визуальные эффекты могут сочетаться непредсказуемо; применяйте и снимайте их осознанно.

## Проверочная сборка

```sh
xcodebuild -project Sileo-lite.xcodeproj -scheme Sileo-lite -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath /tmp/SileoLiteReleaseDerived \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
```

Артефакт релиза: `Sileo-lite-beta0.0.1-unsigned.ipa` (CFBundleShortVersionString 0.0.1, CFBundleVersion 6).

SHA-256 IPA: `c695ca8cbd5b49551f24b31646ea461e4e93f61e43c38bc26dc518483486f71a`
