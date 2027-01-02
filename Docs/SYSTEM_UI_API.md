# SystemUI API — реальные системные мосты v2.2.0

Статус: **Sileo-lite v2.2.0 Tester (build 59)**. API доступен в каждом JavaScript-твике, включая проекты, собранные в **Developer Studio**. Требуется живой Kernel R/W + RemoteCall до SpringBoard. Все вызовы ниже либо выполняют настоящее действие через SpringBoard/Objective-C/CoreMaterial, либо честно возвращают `null`/`false`/ошибку, если класс или селектор отсутствует. Фиктивных «успешных» заглушек нет.

> **Главное.** `SystemUI` — аддитивный слой. Старые твики и их API (`r_*`, `cls`, `views`, `hook`, `pref`, `sileo_*`) не меняются. `on_cleanup` обязателен для всего, что вы включаете. Не используйте API на устройстве без backup: изменение системных view-слоёв и рецептов материалов может привести к respring или нестабильности.

## 1. Новый native bridge материалов SpringBoard

```js
sileo_system_materials_apply(config); // config: object или JSON-строка
sileo_system_materials_stop();
```

Реализация: `CHSBMaterials.m` → `ch_sbmat_apply_json` → `ch_sbmat_apply`. Это реальный CoreMaterial-путь Cyanide: он меняет material recipes и перезагружает существующие material views. Поддерживаемые ключи:

| Ключ | Что меняет |
|---|---|
| `ccModules` | фоны/platter модулей Control Center (`modulesSheer`) |
| `ccBackground` | фон/blur всей панели Control Center (`modulesBackground`) |
| `switcher` | blur App Switcher (`homeScreenBackdrop-application`) |
| `dock` | материал Dock (`dockDark`, `dockLight`) |
| `folder` | фон папок Home Screen |
| `folderBlur` | blur раскрытой папки |
| `notifications` | материал баннеров уведомлений |

Формат каждого значения:

```js
{
  ccModules:     { mode: 1, color: [0.14, 0.16, 0.22, 0.72], blur: 18 },
  ccBackground:  { mode: 1, color: [0.08, 0.09, 0.12, 0.55], blur: 28 },
  switcher:      { mode: 1, blur: 20 },
  dock:          { mode: 1, color: [0.2, 0.2, 0.25, 0.5], blur: 24 }
}
```

- `mode: 0` — Apple visible/default (restore this key).
- `mode: 1` — редактируемый tint/blur материала.
- `mode: 2` — отключить/скрыть материал.
- `color` — RGBA `0…1` (не hex); `blur` — радиус в поинтах. Цвет без `color` использует дефолт системы.
- Неизвестные ключи игнорируются; рецепты, которых нет на конкретной iOS, пропускаются и не считаются успешными.

Очистка: `sileo_system_materials_stop()` применяет пустой конфиг (все ключи — visible). Если RemoteCall отсоединён, native bridge запоминает отложенную очистку и Sileo-lite повторит её после reconnect/restore. Тем не менее **всегда** вызывайте stop из `on_cleanup`:

```js
on_cleanup(function () { sileo_system_materials_stop(); });
```

Ограничения: рецепты (`modulesSheer`, `modulesBackground`, `homeScreenBackdrop-application`, `dockDark` и т. д.) принадлежат конкретной версии iOS. На iOS 27 часть из них может отсутствовать; тогда native-путь вернёт `false`/причину, а не поддельный успех. Изменения рецептов могут не пережить respring и могут быть возвращены системой после перестройки UI.

## 2. Namespace `SystemUI`

Проверка доступности **до** вызовов:

```js
var caps = SystemUI.capabilities();
log(JSON.stringify(caps)); // real class probes in SpringBoard
```

`capabilities()` проверяет классы `SBControlCenterController`, `SBSystemApertureContainerView`, `SBLockScreenManager`, `STUIStatusBar`/`_UIStatusBar`, `SBIconController`, `SBMainSwitcherControllerCoordinator`, `CAFilter` и сообщает только фактические результаты.

### UIKit и Core Animation

```js
var ui = SystemUI.uikit;
var ca = SystemUI.coreAnimation;

var wins = ui.windows();                    // реальные UIWindow SpringBoard
var bg = ui.color("#101018", 0.78);        // UIColor или null
ui.setBackground(someView, "#101018", 0.78);
ui.setAlpha(someView, 0.9);
ui.setHidden(someView, false);
ui.setClipsToBounds(someView, true);
ui.setUserInteractionEnabled(someView, false);
ui.addSubview(parent, child);
ui.layoutIfNeeded(someView);

ca.setCornerRadius(someView, 28, true);     // CALayer.cornerRadius/masksToBounds
ca.setValue(someLayer, "borderWidth", 1.5);
ca.addFilter(someView, "gaussianBlur", 18); // CAFilter; false, если CAFilter отсутствует
ca.removeFilters(someView);
ca.animate(someLayerOrView, "opacity", 0, 1, 0.35, "fade");
```

`uikit.send(target, selector, args)` и `classSend(className, selector, args)` — безопасные обёртки над реальным typed RemoteCall (`__sl_call`) для собственных классов. `sendStrict`/`classSendStrict` выбрасывают ошибку вместо `null`.

> В v2.0.0 нет универсальных `setFrame:`/`setBounds:` в JS: typed bridge не передаёт C-структуры. Не подменяйте это фиктивным `setFrame` — используйте `ca`/UIView API или native helper. `CAFilter` и приватные свойства слоёв могут быть сброшены системным layout-проходом; для persistent-эффектов нужен native-путь или повторное применение по таймеру/hook с пониманием ограничений.

### Control Center

```js
var cc = SystemUI.controlCenter;
if (cc.controller()) {
  log("Control Center есть в SpringBoard");
}
cc.materials({ ccModules: { mode: 1, blur: 18 }, ccBackground: { mode: 1, blur: 28 } });
cc.restoreMaterials();

var mgr = cc.instanceManager();
var list = cc.moduleInstances(); // реальный массив CCUIModuleInstance, если селектор доступен
```

Дополнительно: `cc.overlay()`, `cc.moduleCollection()`, `cc.expandModule(identifier)`, `cc.dismissExpanded()`. Они вызывают реальные `SBControlCenterController.sharedInstanceIfExists`, `CCUIModuleCollectionViewController` и `expandModuleWithIdentifier:`/`dismissExpandedModuleAnimated:completion:` **только после проверки наличия класса/селектора**. Набор классов Control Center менялся между iOS 18, 26 и 27; отсутствующий класс даёт `null/false`.

### Dynamic Island

```js
var island = SystemUI.dynamicIsland;
var containers = island.containers(); // SBSystemApertureContainerView
island.style({
  color: "#050507",
  alpha: 0.92,
  cornerRadius: 32,
  blur: 14
});
// ...
island.clearFilters();
```

`island.viewControllers()` возвращает `SBSystemApertureViewController` из дерева view controllers. `style()` — реальное изменение background/alpha/cornerRadius/CAFilter у контейнеров. Это **не** подмена ActivityKit и не внедрение нового glass-view. Системный layout может вернуть stock-оформление; для постоянного эффекта нужен native-hook/повторное применение. Публичных универсальных API для записи текста в Dynamic Island нет; не используйте вымышленные `island.showText()`.

### Lock Screen

```js
SystemUI.lockScreen.state();
// {locked, visible, active, unlocking} — только чтение реальных SBLockScreenManager-селекторов
SystemUI.lockScreen.backgroundViews(); // SBCoverSheetPanelBackgroundContainerView
SystemUI.lockScreen.timeViews();       // CSProminentTimeView / SBFLockScreenDateView
SystemUI.lockScreen.quickActions();    // CSQuickActionsButton
SystemUI.statusBar.islandGlow({ color: "#66E0FF", radius: 18, opacity: 0.8 });
```

Это read-only инспекция и существующий AniTime/Island Glow native-путь. API намеренно не предоставляет unlock/presentation-хуки: они опасны и не являются обычной системной модификацией.

### Status Bar, Dock, App Switcher

```js
SystemUI.statusBar.setClock("HH:mm:ss");
SystemUI.statusBar.restoreClock();
SystemUI.statusBar.setColors({ wifi: "#66E0FF", cellular: "#B6FF6B", network: "#FFD166", battery: "#FFFFFF" });
SystemUI.statusBar.restoreColors();
SystemUI.statusBar.stringViews(); // STUIStatusBarStringView / legacy _UIStatusBarStringView

SystemUI.dock.listView();         // SBIconListView Dock через SBIconController
SystemUI.dock.material();         // material view Dock, если цепочка селекторов доступна
SystemUI.dock.layout({ dockIcons: 5, columns: 4, rows: 6, hideLabels: false });
SystemUI.dock.restoreLayout();

var switcher = SystemUI.appSwitcher.controller(); // только sharedInstanceIfExists
SystemUI.appSwitcher.materials({ switcher: { mode: 1, blur: 22 } });
```

`appSwitcher.controller()` не делает fallback на `+sharedInstance`: на новых iOS этот вызов может блокировать SpringBoard. Удаление карточек приложений и IMP-swizzle в v2.0.0 не добавлены как «обычные» convenience-методы.

### MilkyWay

```js
SystemUI.milkyway.available(); // true, если native bridge установлен
SystemUI.milkyway.apply({ apps: "com.apple.mobilesafari|Safari\ncom.apple.mobilemail|Mail", scale: 0.72, radius: 18 });
SystemUI.milkyway.stop();
SystemUI.milkyway.resize(0, 10, 80, 320, 420); // реальный frame окна и FBScene
SystemUI.milkyway.focus(0);                // окно становится key, клавиатура идёт в приложение
SystemUI.milkyway.minimize(0, true);        // свернуть в pill; false — восстановить
SystemUI.milkyway.maximize(0, true);        // развернуть окно; false вернуть прежний frame (build 67)
SystemUI.milkyway.close(1);                 // закрыть только окно 1, освободив его FBScene
SystemUI.milkyway.open(1);                  // заново разместить сцену в слоте 1, не трогая остальные
```

`maximize` добавлен в build 67 и использует тот же native-мост; он сохраняет обычный frame и не сбрасывает свёрнутую пилюлю.

Доступны до четырёх реальных app scenes. Это тот же RemoteCall-only bridge, что и `sileo_milkyway_apply/stop`; отдельных заглушек для отсутствующих окон нет. `×` освобождает только одно окно и его scene. `close(index)` оставляет оболочку слота, `open(index)` повторно хостит сцену в нём; остальные окна не пересоздаются. Используются настоящие app icons через UIKit и живые `FBScene`; resize/focus/close/open/minimize требуют live-проверки на тестовых устройствах A13–A20.

### Liquid Glass / Solarium

Глобальные native-функции (не внутри `SystemUI`):

```js
sileo_solarium_apply({ mode: "safe" });   // safe | disable
sileo_solarium_stop();
```

`safe` включает frosted/gray fallback и убирает specular, outer refraction, clear-glass shadows, glass buttons и glass на экране блокировки; агрессивный ключ `com.apple.SwiftUI.DisableSolarium` при этом не ставится. `disable` дополнительно ставит его (стиль iOS 18; на iOS 27 может ломать Control Center). Значения пишутся через `CFPreferences` из процесса SpringBoard; перед первым применением сохраняются исходные значения, `stop` их восстанавливает. Для визуального эффекта нужен respring или перезапуск приложений. Доступно с build 67.

### SpringBoard

```js
SystemUI.springBoard.windows();
SystemUI.springBoard.viewControllers();
SystemUI.springBoard.viewControllersOfClass("SBLockScreenViewControllerBase");
SystemUI.springBoard.materials({ folderBlur: { mode: 1, blur: 12 } });
SystemUI.springBoard.floatingDock({ showRecent: true, showLibrary: true });
```

`materials/restoreMaterials/layout/restoreLayout/floatingDock/restoreFloatingDock` — обёртки над существующими реальными native-методами. `viewControllersOfClass` проходит окна → rootViewController → childViewControllers и использует реальный `isKindOfClass:`.

### Проверка build 59

`SystemUIDeveloperAPITests` загружает JavaScript-prelude и проверяет наличие ключевых точек входа: `SystemUI.dynamicIsland.style`, `containers`, `viewControllers`, `clearFilters`, `SystemUI.controlCenter.materials`, `SystemUI.springBoard.restoreMaterials`, `SystemUI.statusBar.islandGlow`, `SystemUI.coreAnimation.addFilter` и `SystemUI.style`. Дополнительно в `SystemUI` доступны обёртки `uikit.views`, `uikit.viewControllers`, `uikit.hasClass`, `uikit.createView`, `coreAnimation.setValue/value`, `springBoard.restoreMaterials` и другие методы из namespace. Отсутствие класса/селектора на iOS 27 по-прежнему возвращает `null`/`false`, а не фиктивный успех.

## 3. Совместимость и ограничения

- **Аддитивность.** Существующие глобальные имена не изменены; старые твики не должны ломаться из-за появления `SystemUI`. `always` теперь выполняет реальный удалённый class_replaceMethod override с константным IMP; `hook` остаётся polling-адаптером, `filter` пока не реализован.
- **RemoteCall обязателен.** Без живого SpringBoard-сеанса native-вызовы возвращают `false`/ошибку; JS не падает. `SystemUI` не эмулирует SpringBoard в процессе Sileo-lite.
- **Не всё переживает respring.** Material recipes и слои могут быть сброшены системой; для постоянных эффектов нужен native-путь или повторное применение с грамотным lifecycle.
- **iOS 27.** Фактическая проверка на iOS 27.2.1 ограничена сборкой и self-check; часть методов взята из открытых iOS 18–26 реализаций. Классы/селекторы на iOS 27 всегда проверяются динамически перед вызовом. Если Apple убрала класс, API вернёт `null/false`.
- **Нет универсального frame API.** Struct-аргументы (`CGRect`, `UIEdgeInsets`) требуют отдельного raw-моста и в v2.0.0 не выдаются за поддерживаемые.
- **Безопасность.** Системные модификации могут привести к respring/панике. Держите backup, тестируйте на тестовом устройстве, не включайте всё сразу.

## 4. Открытые источники и что именно проверено

- [Cyanide-terminus](https://github.com/HardeNNN/Cyanide-terminus) — реальный `sb_materials.m` (CB `ccModules`, `ccBackground`, `switcher`, `dock`, `folder`, `folderBlur`, `notifications`), iOS 27 usage в `darksword_layout.m`, `app_switcher.m`, `locked_previews.m`. Использован как основа native materials bridge.
- [Cyanide](https://github.com/0xjohnnydev/cyanide) — `ViewController.m`, `statbar.m`, `nsbar.m`, experimental `NotificationIslandLiveActivityBridge.swift`.
- [LGS](https://github.com/yym5201314/LGS) — iOS 27-targeted hooks Control Center/SystemUI; README указывает, что устройство/компиляция не подтверждены, поэтому его селекторы не считаются гарантированными.
- [CCSupportTemplates](https://github.com/opa334/CCSupportTemplates) — headers `CCUIModularControlCenterOverlayViewController`, `CCUIModuleCollectionViewController`, `CCUIContentModuleContainerViewController`, `CCUIColorButtonModuleView` и др.
- [ShimaStyle](https://github.com/34306/ShimaStyle), [Liquidass](https://github.com/winaviation-tweaks/liquidass) — Dynamic Island container/private part anchors, CAFilter-подходы.
- [AODWake](https://github.com/ZMzwzh/AODWake), [BigTime](https://github.com/SorenNing/BigTime) — Lock Screen view/class anchors.

Примечание: iOS 27 — закрытая система, публичных полных SpringBoard headers для неё нет. Все mutating-пути в Sileo-lite требуют собственной проверки на устройстве; исследование открытых репозиториев не заменяет live-тест.
