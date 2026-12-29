# Sileo-lite beta0.0.1 (build 5) — экспериментальная сборка

> **НЕ ПРИГОДНА К ИСПОЛЬЗОВАНИЮ.** Это ранняя beta для разработки и тестирования. Приложенный IPA не подписан и не устанавливается обычным способом на заблокированный iPhone. Kernel R/W, RemoteCall и JS-твики могут перезапустить SpringBoard, вызвать kernel panic или потерю данных. Не устанавливайте на основное устройство.

## Что добавлено

- **Gravity 2.0.0 переписан на новый native core из `Sources/Larp-iOS-main`.** Вместо старого Gravity Lite используются CoreMotion/NSInvocation-цепочка и native таймер SpringBoard. Режимы: `tilt` (наклон + shake), `fall` (свободное падение) и `shake` (встряхнуть — иконки упали, ещё раз — вернулись). Настройки: mode, strength, bounce. Live-тест: **35 Home Screen иконок**, `Tilt & Shake enabled`, восстановление через `on_cleanup`.
- **Исправлено «Gravity включается и сразу отключается».** Новый manifest-флаг `background: persist`: при уходе Sileo-lite в фон native-эффект остаётся в SpringBoard и виден на Home Screen, тогда как RemoteCall и kernel carrier всё равно безопасно отсоединяются. Background cleanup больше не снимает visual-эффекты с этим флагом.
- **Ещё четыре native-визуала:** **Snow** (CAEmitter-снег; density/size/speed/fillScreen), **Icon Shapes** (circle/heart/tripleDrop; live на 13 иконках), **Icon Bounce** (lift), **Cylinder** (rotation/reverse). Каждый — настоящий эффект SpringBoard, с параметрами в `config`, кнопкой Change, `on_cleanup` и live-подтверждением применения/снятия.
- **Все native-компоненты компилируются только из проверенных встроенных исходников** (`Larp-iOS-main`: Gravity, Snow, Icon Shapes, Icon Bounce, Cylinder). Пользовательские dylib/SpringBoard extensions по-прежнему не загружаются.
- **Встроенный репозиторий.** Источник **Sileo-lite Library** с URL `https://hayaralv.github.io/Sileo-lite/repo/` уже находится в Sources, помечен системным, не удаляется и обновляется при запуске. Сейчас в нём **9 пакетов**; после установки приложения их можно ставить обычным UI. Дубликаты источника схлопываются.
- **Библиотека обновлена:** Gravity 2.0.0, Snow, Icon Shapes, Icon Bounce, Cylinder, Open Settings, Open Safari и безопасные test fixtures. Сайт: [hayaralv.github.io/Sileo-lite/](https://hayaralv.github.io/Sileo-lite/).
- **Полное руководство разработчика:** [`Docs/TWEAK_AUTHORING.md`](../Docs/TWEAK_AUTHORING.md) — все способы (`action`, `persistent`, native visual bridges, RemoteCall), manifest, config/цвета, cleanup, lifecycle, сборка `.deb`, установка, публикация и чек-лист. Ссылка на неё стоит в начале README и в разделе «Разработчикам твиков».
- Runtime по-прежнему содержит только три секции; System Console, Logs и Policy остались в Settings. Демо-твики в IPA пока оставлены как временный тестовый fallback, но основной путь установки — встроенный репозиторий/локальный `.deb`.
- **Исправлен краш Sources при свайпе вниз.** Причина на iOS 27: private KVC `value(forKey: "_badge")` в `SourcesViewController.refreshSources` бросал `NSUnknownKeyException`. Убраны все `_badge`-KVC и `UIActivityIndicatorView.Style(rawValue: 5)`; refresh использует публичные `tabBarItem.badgeValue` и `UIRefreshControl`. Регрессия проверена реальным refresh-путём на устройстве через DEBUG-only `SILEO_DEBUG_REFRESH_SOURCES=1`.
- **Защита от дублей package ID.** Старый краш `Dictionary(uniqueKeysWithValues:)` в `RepoManager` устранён: `CatalogSanitizer` схлопывает записи по source+package с сохранением новейшей версии, а `packageDict` использует безопасный `uniquingKeysWith`.
- **Завершение в background.** Если приложение уже приостановило carrier, `applicationWillTerminate` больше не блокирует main-thread на длительном `ds_fini` (ANE unload мог превышать 5-секундный watchdog). Зачистка ставится в очередь и не мешает штатному завершению.
- **`/repo/` больше не 404.** Добавлена HTML-страница репозитория `site/repo/index.html` со ссылками на `Packages`, `.deb` и библиотеку. Проверено: `repo` → 301 → `repo/` 200, `repo/Packages` 200, `repo/debs/DemoGravity-2.0.0.deb` 200.
- **Install / Replace в Packages.** Confirm в очереди теперь действительно запускает compatibility-транзакцию (`queueStarted` больше не просто ставит флаг). Устаревший download-lock не оставляет кнопки Install/Modify серыми: они блокируются только при реально идущем `AppModel.isApplying`. После успешной/неуспешной транзакции lock и queue-состояние сбрасываются.

## Что реально проверено

- Debug-сборка подписана, установлена и запущена на iPhone 14 Pro, iOS 27.2.1 (24B156).
- Финальный обычный прогон: `TEST SUCCEEDED`, **47 выполнено, 7 live пропущено, 40 прошло, 0 падений**. Live-тесты запускаются только с `TEST_RUNNER_SILEO_LIVE_TWEAK_DEMO=1`.
- Live: `ds_run()`/libkrw (`selftest rc=0`), RemoteCall/SpringBoard, `UIApplication.openURL:options:completionHandler:` → MobileSafari.
- Live Gravity 2.0.0: 35 иконок, physics + Tilt & Shake, `sileo_gravity_stop` → `Gravity: original icon parents and geometry restored.`
- Live Snow (`Snow applied. Return to the Home Screen.` → `Snow removed.`), Icon Shapes (`Circle mask applied to 13 loaded icons` → `Original icon shapes restored`), Icon Bounce и Cylinder: apply/cleanup каждого подтверждены.
- Live persistence: visual-эффект пережил `RemoteCallBridge.suspendForBackground()` (cleanup не выполнялся), затем после foreground RemoteCall пересоздался и явный `engine.stop` снял эффект.
- Ранее подтверждены: background через Safari + SIGKILL без новых panic, настоящий respring (SpringBoard PID 37→625, teardown до payload) и отсутствие новых `panic-full-*`.
- Встроенный источник после запуска: Sources = один `Sileo-lite Library`, `isSystem=true`, обновление до 9 пакетов, welcome загрузил 9. Сайт отдаёт `library.json`/`repo/Packages` с 9 пакетами.
- Sources pull-to-refresh: DEBUG-хук вызвал реальный refresh, в логах `DEBUG Sources refresh requested`, `DEBUG Sources refresh returned`, `Index refreshed: Sileo-lite Library :: 9 packages`; приложение осталось живо. Краш-репорт `Sileo-lite-2026-12-29-211957.ips` подтвердил исходный KVC `_badge`.

## Известные ограничения

- **Unsigned IPA** — обычная установка невозможна; нужна ваша подпись/переподпись.
- **Визуальный осмотр глазами** недоступен на этом Hackintosh (iPhone Mirroring нет). Применение подтверждено live-логами SpringBoard и тестами, но не скриншотами.
- **Force kill.** `on_cleanup` не выполняется, если приложение убито из app switcher; native-эффект может остаться до respring. Для Gravity в режиме `shake` второй shake возвращает иконки. При respring/terminate cleanup выполняется.
- **Очередь установки (UI, отложено).** После нажатия на «Очередь»/«Изменить» оригинальный downloads-popup на iOS 27 может показать белую плашку на весь экран с обрезанной синей кнопкой внизу. Это записано в [`ROADMAP.md`](../Docs/ROADMAP.md), раздел 3a; логика Confirm/Install/Replace при этом исправлена.
- **CoreMotion.** `tilt`/`shake` требуют CoreMotion в SpringBoard. Если tilt недоступен, остаётся обычное падение (и это пишется в Logs).
- **In-app JS→deb builder** пока отсутствует и вынесен в [`ROADMAP.md`](../Docs/ROADMAP.md).
- Native library/SpringBoard extension пользователя не поддерживаются. XZ/zstd и maintainer scripts не поддерживаются. Репозиторий неподписанный, поэтому пакеты требуют подтверждения Unknown.
- Конфликтующие визуальные эффекты могут сочетаться непредсказуемо; применяйте и снимайте их осознанно.

## Проверочная сборка

```sh
xcodebuild -project Sileo-lite.xcodeproj -scheme Sileo-lite -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath /tmp/SileoLiteReleaseDerived \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
```

Артефакт релиза: `Sileo-lite-beta0.0.1-unsigned.ipa` (CFBundleShortVersionString 0.0.1, CFBundleVersion 5).

SHA-256 IPA: `050f501f5e3f3df821eca172f0308122344f0c4be5fca6ebadaf4e1f73682849`
