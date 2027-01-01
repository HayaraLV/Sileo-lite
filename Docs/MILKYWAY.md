# MilkyWay: оконный режим в Sileo-lite

Статус: закрытый тест. Реализация использует **только SpringBoard RemoteCall**: без загрузки dylib в SpringBoard, без MobileSubstrate-хуков, без обхода code signing и без SPTM. Окна — настоящие `UIWindow` SpringBoard, в которых размещены живые app scenes.

## Что умеет

- До четырёх приложений одновременно, сетка 1–2 колонки.
- Каждое окно — отдельный `UIWindow` с заголовком, именем приложения, кнопкой закрытия `×` и скруглением.
- Окно перетаскивается за заголовок. Палец двигает именно окно, а содержимое приложения остаётся интерактивным.
- Размер и радиус скругляния задаются в **Change** карточки пакета. Список приложений — поле `apps` в формате `bundleID|Имя`.
- Приложение, установка и обновление не включают окна. Пользователь включает пакет вручную; **All On/All Off** учитывает его как persistent-твик.
- Выключение закрывает окна, отцепляет scene views, останавливает polling и silent-audio; кнопка `×` закрывает только одно окно.

Пакет базового репозитория: `com.hayaralv.demo.milkyway` (`DemoMilkyWay-1.0.0.deb`), опубликован в `gh-pages` 2027-01-01 с `supportedBuilds: ["45", "46", "47"]`. Live-проверка окон не пройдена; не включать до отдельного безопасного теста.

## Как это работает

1. `CHMilkyWay.m` создаёт через RemoteCall окна SpringBoard и размещает их в сетке.
2. `stagestrip_milkyway_open` находит live `FBScene` приложения, переводит scene в foreground/live-rendering и создаёт host view. Это тот же путь, который используется RemoteCall-only StageStrip; код взят из Houdini27 (AGPL-3.0). У stagestrip свой `CYRemoteCompat`-слой, поэтому `SileoLiteVisualTweaks.bindSessionLocked()` привязывает и `ch_remote_set_session(proc)`, и `CYRemoteCompat::gCYProc` (через `ch_milkyway_bind_cy_session`).
3. На заголовок ставится `UIPanGestureRecognizer`. Его target — `NSInvocation` с безопасным no-op `setNeedsLayout`; UIKit вызывает его через `invoke`.
4. Sileo-lite не может получать touch-события из SpringBoard, поэтому лёгкий поток опрашивает `state` и `translationInView:` каждого pan-жеста через RemoteCall (30 мс) и двигает окно через `setCenter:`.
5. Пока окна открыты, `SileoLiteVisualTweaks.milkywayBackgroundHold` запрещает обычный background teardown RemoteCall. `AudioKeepAlive` запускает беззвучный WAV с `UIBackgroundModes=audio`, чтобы iOS не усыпляло процесс с polling-циклом.
6. При обычном выключении пакета, All Off, respring, terminate и следующем подключении RemoteCall выполняется `ch_milkyway_stop`. После force-quit маркер `SileoLiteMilkyWayWindowsPresent` заставляет очистить окна при следующем подключении RemoteCall.

## Manifest и bridge

Пакет — обычный `.deb` с JavaScript-манифестом; новых native plugin ABI он не требует. Ключевые поля:

```json
{
  "id": "com.hayaralv.demo.milkyway",
  "runtime": "javascript",
  "activation": "persistent",
  "background": "persist",
  "permissions": ["remote-call", "configuration", "milkyway-windows"],
  "config": [
    {"key": "apps", "type": "text", "defaultValue": "com.apple.mobilesafari|Safari,com.apple.MobileSMS|Messages,com.apple.mobilenotes|Notes"},
    {"key": "scale", "type": "slider", "minimum": 0.45, "maximum": 0.95, "defaultValue": "0.72"},
    {"key": "radius", "type": "slider", "minimum": 8, "maximum": 30, "defaultValue": "18"}
  ]
}
```

JS bridge:

```js
var ok = sileo_milkyway_apply({
  apps: "com.apple.mobilesafari|Safari\ncom.apple.mobilemail|Mail",
  scale: 0.72,
  radius: 18
});
sileo_milkyway_stop();
```

`apps` — до четырёх строк `bundleID|Отображаемое имя`, разделённых `\n`. JS-пакет также принимает список через запятую/точку с запятой. Bridge входит в allowlist анализатора, требует capabilities `remote-call` и `milkyway-windows`, поддержан в mock-sandbox (`TweakSandbox`) и проверяется тестом `testMilkyWayBridgeIsKnownAndRunsInMockSandbox`.

## Ограничения

- Нет long-press в app switcher и отдельного пикера приложений: список задаётся текстом `bundleID|Имя` в **Change**. Это сознательно простая первая версия, а не полная копия MilkyWayReborn.
- Только перемещение за заголовок; углового resize и кнопок min/max пока нет. Закрытие `×` скрывает окно, пакет остаётся включённым.
- Нет инъекции/хуков в SpringBoard, поэтому нет перехвата системных жестов и автоматического открытия по long-press.
- Нужен живой RemoteCall. Беззвучный audio hold и опрос жестов расходуют батарею; оставлять окна включёнными на ночь не рекомендуется.
- Ради drag-цикла RemoteCall и kernel carrier намеренно остаются активными в background. Это повышает риск по сравнению с обычными визуалами, которые отсоединяют RemoteCall. При ошибке используйте выключение пакета, respring или кнопку **All Off**.
- Force-quit Sileo-lite может оставить окна SpringBoard до следующего подключения RemoteCall/respring. Маркер очистки помогает, но не заменяет respring.
- Это не загрузка Cydia/MobileSubstrate `.dylib` в SpringBoard. Код windowing выполняется в процессе Sileo-lite и управляет объектами SpringBoard через RemoteCall.

## Проверка

- `build-for-testing` и Release-сборка должны проходить; `testMilkyWayBridgeIsKnownAndRunsInMockSandbox` проверяет анализатор и mock-sandbox.
- Live-проверка обязательна: включить пакет при живом Runtime, увидеть окна, перетащить каждое за заголовок, закрыть `×`, выключить пакет, проверить Logs и следующее подключение RemoteCall.
- Не запускать `xcodebuild test` на устройстве с активными окнами, RemoteCall или твиками. Автотест-раннер по-прежнему запрещён.

## Если пакет включён, но окон нет

- В `Logs` строка `MilkyWay: native bridge is unavailable in this build` означает, что на телефоне установлена старая сборка приложения без `sileo_milkyway_*`. Нужна сборка **не ниже build 42** (в этой ветке — `Sileo-lite-v2.0.0-beta0.0.3.ipa`, CFBundleVersion 42); одной установки `.deb` недостаточно. Проверьте **Settings → Version**.
- `MilkyWay: native bridge is unavailable` также появляется, если установлен только старый `.dylib`/пакет из другой сборки — переустановите `DemoMilkyWay-1.0.0.deb` через **Import Local .deb**.
- Если bridge есть, но `sileo_milkyway_apply -> failed`, откройте Logs: там будут строки `[MILKYWAY]` о сцене/приложении. Проверьте живой Runtime, правильные bundle ID (Safari — `com.apple.mobilesafari`) и что приложение установлено.
- После установки нового IPA пакет MilkyWay остаётся установленным; выключите и снова включите его, если старый JS-движок не перезапустился сам.
