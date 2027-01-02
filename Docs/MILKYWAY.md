# MilkyWay Windows

`com.hayaralv.demo.milkyway` — закрытый экспериментальный оконный режим Sileo-lite: до четырёх живых сцен приложений (`FBScene`) в отдельных `UIWindow` процесса SpringBoard. Текущая проверенная сборка — **2.3.7 (build 67)** на iPhone 14 Pro, iOS 27.2.1.

Исходная концепция — MilkyWay2 (akusio) и MilkyWayReborn (34306). В Sileo-lite используется RemoteCall-only перенос из Houdini27 (AGPL-3.0): `CHMilkyWay`, сценовый хостинг `stagestrip` и `AudioKeepAlive`. Пользовательский dylib в SpringBoard не загружается, SpringBoard-хуки и SPTM bypass не используются.

## Управление

`Sileo-lite → пакет MilkyWay Windows → Configure Parameters`:

- **Apps** — до четырёх записей `bundleID|Name` через запятую или с новой строки.
- **Window Scale** — 45–95 %.
- **Corner Radius** — 8–30 pt.

На окне:

- заголовок перетаскивается пальцем;
- кнопки автоматически зеркалируются: у левой половины экрана `[×][–]` слева, у правой — справа;
- кнопка со стрелкой разворачивает окно и возвращает прежний размер;
- угловая ручка меняет размер, в заголовке во время жеста показывается `W×H`;
- `–` сворачивает окно в компактную перемещаемую пилюлю, `+` возвращает его;
- `×` закрывает только этот слот, после чего окно можно открыть заново.

JS API:

```js
SystemUI.milkyway.apply({ apps: "com.apple.mobilesafari|Safari", scale: 0.72, radius: 18 });
SystemUI.milkyway.stop();
SystemUI.milkyway.focus(0);
SystemUI.milkyway.minimize(0, true);
SystemUI.milkyway.maximize(0, true);
SystemUI.milkyway.close(1);
SystemUI.milkyway.open(1);
SystemUI.milkyway.resize(0, 20, 80, 320, 420);
```

Глобальные функции `sileo_milkyway_apply/stop/resize/focus/close/open/minimize/maximize` доступны из JS в обход `SystemUI`.

## Что изменено в build 67

- **Поиск сцены SpringBoard.** `mw_window_scene` использует `stagestrip_springboard_window_scene`: `UIWindowScene` берётся из `SBMainWorkspace.mainWindowScene`, `keyWindow`, `connectedScenes` (предпочтительно `isMainDisplayWindowScene`/`homeScreenController`) и `windows`. Это устраняет ошибку `SpringBoard window scene unavailable`, когда у `UIApplication` в SpringBoard нет `keyWindow`.
- **Запуск приложений.** Приоритетно используется `-[UIApplication launchApplicationWithIdentifier:suspended:]` — тот же путь, что в Jinsb/AppInject. `SBSLaunchApplicationWithIdentifier` и `cyanideStageStripOpen:` остаются fallback; лог теперь показывает `uiApp`, `uiResult`, `worker` и `main`.
- **Нативные контролы.** Зеркалирование, maximize, ручка ресайза и пилюли описаны выше. `maximize` сохраняет обычный frame и доступен из JS.
- **Фон.** `AudioKeepAlive` использует цифровую тишину с громкостью 0.01 (нулевая громкость на iOS 27 может считаться отсутствием воспроизведения). В логе: `MilkyWay background hold | silent audio active`. После ухода Sileo-lite в фон drag-polling продолжал обрабатывать жесты во время теста.

## Live-проверка build 67

- Реальный пакет применил три сцены: Safari, Messages и Notes — `applied windows=3/3`.
- Resize (frame 145,140 235×360), focus, maximize on/off (frame 8,54 377×774), minimize on/off, close и reopen вернули `true`; после reopen — снова 3 окна.
- Открытие/закрытие и перетаскивание наблюдались в логах; переключения `controls=left/right` подтверждают зеркалирование и работу drag-цикла. Пальцевый жест по ручке ресайза автоматически не воспроизводился — его стоит проверить вручную.
- Panic-счётчик остался **86**; новых panic-файлов не появилось.

## Границы

- Это **не** полноценный MilkyWayReborn и не `.dylib`-твик: в SpringBoard не внедряется код, все жесты/кнопки опрашиваются из Sileo-lite через RemoteCall.
- **Нет встроенного бокового дока/пузыря** с реальными иконками и подписями приложений, **нет API списка установленных приложений и иконок для JS**, нет JS-событий `opened/minimized/closed/focused/resized` и нет автоматической перестройки под поворот экрана.
- **Фоновая работа зависит от audio hold.** Пока пакет активен, `AppModel` держит RemoteCall/carrier; при отказе аудиосессии или принудительном завершении Sileo-lite окно может перестать двигаться/исчезнуть до respring. Force-quit с живым RemoteCall остаётся рискованным.
- **Нет глобального app/SpringBoard-загрузчика** для сторонних dylib; ABI native-plugin на iOS 18+ не умеет загружать dylib из data-контейнера (`code signature invalid`). Cask и MilkyWay поэтому работают как встроенные/RemoteCall-движки.

Для настоящей «полной» поддержки SideFloat нужен внедрённый SpringBoard-загрузчик и нативный рантайм/Jinsb-инъекция либо отдельный нативный оконный менеджер. Текущая база — рабочий RemoteCall-вариант с проверенными apply/stop/resize/focus/maximize/minimize/close/open и drag/mirror.
