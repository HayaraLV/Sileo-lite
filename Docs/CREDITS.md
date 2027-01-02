# Разработчик и благодарности

**Разработчик Sileo-lite — HayaraLV.**

**Поддержка:** все устройства на **iOS 27.0–27.2.1**; исторически протестировано на **iPhone 16 Pro и iPhone 14 Pro**; build 67 проверен на **iPhone 14 Pro (iOS 27.2.1)**.

Актуальный полный текст также встроен в приложение: **Settings → About → Developer & Thanks → Acknowledgements & Licenses** (исходник — [`SileoCredits.swift`](../Sileo-lite/SileoCompat/SileoCredits.swift)). Экран благодарностей локальный: он больше не загружает `sileo-team.json` или другие данные с серверов Sileo. Ссылки ниже проверены и открывают GitHub-страницы проектов.

## Оригинальный интерфейс

**Sileo Team и участники Sileo** — оригинальные UIKit-контроллеры, XIB, storyboard и ресурсы.
[github.com/Sileo/Sileo](https://github.com/Sileo/Sileo)

В исходниках и заголовках указаны CoolStar, Amy While, Skitty, Serena, Jamie Bishop и другие участники. Перенесён только UI; backend Sileo не включён. Sileo-lite использует собственное ядро и адаптеры `SileoCompat`.

## Kernel R/W, RemoteCall и рантайм

- **Ping-2o / lara-f2** — поддержка fork, интеграция libkrw F2 backend, wide-VA/MTE, ANE-профили, compiler-clone transport, lifecycle и respring, [github.com/Ping-2o/lara-f2](https://github.com/Ping-2o/lara-f2), [ios-offsets-db](https://github.com/Ping-2o/ios-offsets-db). Лицензия lara-f2 — GNU AGPL-3.0.
- **rooootdev / lara и участники** — upstream kernel R/W, RemoteCall и JavaScript runtime. Вклад: wh1te4ever (kernel-exploit helper), Duy Tran (RemoteCall), AppInstalleriOS (offsets), jailbreak.party (dirtyZero), lunginspector, Jurre, neon, Skadz, hxhlb, leminlimez, 0xjohnny, opa334, AlfieCG и другие. [github.com/rooootdev/lara](https://github.com/rooootdev/lara).
- **MinePlayer16** — JavaScriptCore tweak runner, QuickLoader/RepoTweaks bridge, вклад в JavaScript-движок lara. [github.com/MinePlayer16](https://github.com/MinePlayer16).
- **Terminus / Revealer Team** — compiler-clone transport и семантика полей профиля; производный код под GPL-3.0. Демо Terminus (SpringBoard overlay-окно с PNG и `CABasicAnimation`) использовано как технический ориентир для собственного Sileo Orbit; реализация Sileo Orbit написана в Sileo-lite. Вклад: 0xjohnny (ANE exploit), ecc521, forcequit, htrowii, weezerOSINT, Zword, Alfie CG, opa334, wh1te4ever, Siguza. [github.com/Revealer-team/Terminus](https://github.com/Revealer-team/Terminus).
- **kolbicz / Cyanide и участники** — feature/UI-порты, включая JavaScript tweak tooling, под AGPL-3.0. Вклад: opa334, wh1te4ever, rooootdev/lara, d1y/cyanide-ios, hxhlb, tomt000, rpetrich, Julio Verne, leminlimez и участники Cyanide. [github.com/kolbicz/Cyanide](https://github.com/kolbicz/Cyanide).
- **Larp-iOS / Larp contributors** — upstream native visual core из `Sileo-lite/Sources/Larp-iOS-main`: Gravity 2 (CoreMotion/NSInvocation), Home Snow, Icon Shapes, TweakLoader-хелперы, `NativeTweaks.m` (включая Status Clock/Status Bar Colors/Island Glow), `AnimeClock.h` и GIF-ресурсы FlexClock. Экспериментальный Icon Bounce остаётся в upstream-дереве, но с build 13 не публикуется. Исходники и лицензии лежат в этой папке; используются Julio Verne's Gravity-происхождение и наработки Cyanide/сообщества. [github.com/Lumid-Off/Larp-iOS](https://github.com/Lumid-Off/Larp-iOS).
- **MilkyWay / MilkyWayReborn** — оконный режим и исходная концепция плавающих приложений: **akusio** (оригинальный MilkyWay2) и **34306** ([MilkyWayReborn](https://github.com/34306/MilkyWayReborn), [jinsb](https://github.com/34306/jinsb), `tweak_sources/MilkyWay`). В Sileo-lite перенесён RemoteCall-only вариант из **Houdini27** ([github.com/jaycetheog081-ux/Houdini27](https://github.com/jaycetheog081-ux/Houdini27), AGPL-3.0): `CHMilkyWay`, сценовый хостинг stagestrip и `AudioKeepAlive`; перетаскивание заголовка и интеграция с Sileo-lite добавлены в этой ветке. Код `CHMilkyWay` не инжектирует dylib в SpringBoard и не использует SPTM.
- **Liquid Glass / Solarium** — набор ключей Safe Solarium Disable и исследование Liquid Glass на iOS 27 основаны на `LiquidGlassView`/`TweakProfileStore` из [lara](https://github.com/rooootdev/lara) (в самом lara код Liquid Glass атрибутирован leminlimez, Duy Tran, lunginspector и jurre111), дополнительные имена ключей — из исследования Nugget. Реализация Sileo-lite: `CFPreferences`-мост через SpringBoard, бэкап и откат.
- **tr3tol / FlexClock** — anime digit GIF artwork и источник вдохновения для `AnimeClock.h`; artwork остаётся собственностью авторов, исходные файлы и provenance сохранены. [github.com/tr3tol/FlexClock](https://github.com/tr3tol/FlexClock).
- **yandevelop** — AniTime name и оригинальная концепция анимированных lock-screen character clock; реализация Sileo-lite основана на Larp AnimeClock/FlexClock. [github.com/yandevelop/AniTime](https://github.com/yandevelop/AniTime).
- **RomashkaTea / Fluidity** — animation-speed tweak logic, GPL-3.0. [github.com/RomashkaTea/Fluidity](https://github.com/RomashkaTea/Fluidity).
- **Cask 3** — Ryan Nair ([ryannair05/Cask-3](https://github.com/ryannair05/Cask-3), Apache-2.0, v1.0.3), inspired by the original Cask by Ryan Petrich. Sileo-lite port: table-scroll animations, all 16 styles and configurable duration; in-process engine plus native-plugin package metadata (`DemoTweaks/Sources/Cask3`).
- **Cylinder-Reborn / Cylinder** — Ryan Nair (ryannair05), Reed Weichler (rweichler), bundled script contributors Beta382, JGTweaks, KnifeOfPi, Qaanol, ViktorX11, cylgom, gertab, r_idn, supermamon; Lua-скрипты и их bundle — MIT. [github.com/ryannair05/Cylinder-Reborn](https://github.com/ryannair05/Cylinder-Reborn).
- **ios-cylinder engine + Jinsb Cylinder driver** — полный движок `cylinder.m`/`cylinder_recorder.m` и лицензии взяты из `Sileo-lite/Sources/ios-cylinder-main` (AGPL-3.0; см. `LICENSE`, `Cyanide/LICENSE-Cylinder`), драйвер/выбор эффекта Jinsb — из [github.com/34306/jinsb](https://github.com/34306/jinsb). В build 49 движок и Lua 5.5.1 встроены в базовую цель по прямому запросу владельца и используются только в device-only сборке; пакет `com.hayaralv.demo.cylinder` 2.0.0 устанавливает эффект через RemoteCall. При распространении бинарников/исходников необходимо соблюдать AGPL-3.0 и MIT-условия upstream.
- **Lua 5.5.1** — Lua.org, PUC-Rio, MIT. [github.com/lua/lua](https://github.com/lua/lua).
- **Lars Fröder (opa334)** — ChOma и XPF, MIT. [github.com/opa334/ChOma](https://github.com/opa334/ChOma).
- **Alfie CG** — libgrabkernel2, MIT. [github.com/alfiecg24/libgrabkernel2](https://github.com/alfiecg24/libgrabkernel2).
- **Siguza** — libkrw kernel R/W API. [github.com/Siguza/libkrw](https://github.com/Siguza/libkrw).
- **RootHide** — RootHideManagerApp, MIT. [github.com/RootHide](https://github.com/RootHide).
- **TheRealClarity / ClearSword** — style reference для документации эксплуатации, указан в credits lara. [github.com/TheRealClarity/ClearSword](https://github.com/TheRealClarity/ClearSword).
- **willenborg.dev** — публичный разбор CVE-2026-132412, использованный как ориентир для KASLR slide техники. [willenborg.dev/blog/missed-a-spot](https://willenborg.dev/blog/missed-a-spot/).

Исходные тексты лицензий движка лежат в `Sileo-lite/Engine/lara/licenses/`, `Sileo-lite/Engine/lara/kexploit/` и подкаталогах `classes/` (AGPL-3.0, GPL-3.0, MIT).

## UI и runtime-библиотеки

- **elihwyma** — Evander, LNZTreeView, Onboarding и Sileo fork of LNPopupController. [github.com/elihwyma](https://github.com/elihwyma).
- **LeoNatan** — оригинальный LNPopupController. [github.com/LeoNatan/LNPopupController](https://github.com/LeoNatan/LNPopupController).
- **hbang** — Alderis (Apache-2.0). [github.com/hbang/Alderis](https://github.com/hbang/Alderis).
- **evgenyneu** — Cosmos. [github.com/evgenyneu/Cosmos](https://github.com/evgenyneu/Cosmos).
- **SwipeCellKit и участники** — SwipeCellKit. [github.com/SwipeCellKit/SwipeCellKit](https://github.com/SwipeCellKit/SwipeCellKit).
- **johnxnguyen** — Down. [github.com/johnxnguyen/Down](https://github.com/johnxnguyen/Down).
- **michaeleisel** — ZippyJSON. [github.com/michaeleisel/ZippyJSON](https://github.com/michaeleisel/ZippyJSON).
- **RepositoryStandards** — DepictionKit. [github.com/RepositoryStandards/DepictionKit](https://github.com/RepositoryStandards/DepictionKit).
- **jQuery Foundation и участники Esprima** — Esprima 4.0.1 (BSD-2-Clause). [github.com/jquery/esprima](https://github.com/jquery/esprima).

## Порты Jinsb/Cyanide-твиков (2.0.0 RC)

45 уникальных пакетов в базовом репозитории импортированы из источников, указанных владельцем проекта. Исходный JavaScript сохранён с авторскими комментариями; два скрипта получили семантически эквивалентные синтаксические правки для парсера Esprima 4. Полный список, версии, URL и SHA-256 — в [`Docs/PORTED_TWEAKS.md`](PORTED_TWEAKS.md) и `DemoTweaks/Sources/Ports/port-index.json`.

В build 50 два порта **Lober26 DuoBar Capsule/Ring** (1.1.1) получили локальную совместимую правку поиска Wi‑Fi-значка iOS 26/27: `STUIStatusBarImageView` перед батареей теперь распознаётся как Wi‑Fi, сила сигнала по-прежнему берётся из `currentData.wifiEntry`. Авторство и источник upstream сохранены; обновлённые SHA-256 скриптов зафиксированы в `port-index.json`.

- **LumiRepo (repo.ya-ebal.mom) — Lumid.** FlexClock (после tr3tol/FlexClock, GPL-3.0), Glass Island (после khanhduytran0, MIT), Gravity (после Larp/Cyanide/Julio Verne, AGPL-3.0), Icon Shapes и Island Glow (после Larp, AGPL-3.0), LineageQS (после MakrSas, Apache-2.0), Snow & Rain, iPad Dock (после Larp; Cyanide/floating dock — kolbicz и Banana).
- **Nexium (nexiumdevv.github.io/nexium-repo) — nexium.** BannerDrop, ControlCenterHUD, HomeBar, NotifyPop, SuckClose, SwitcherPop и Sileo-lite-совместимая сборка DuoIcons (исходная концепция DuoIcons — Nexium; загрузочный `.deb` указывает автора HayaraLV).
- **Mtech Source (iosfreeM/Reposss) — Mtech.** Mtech Snow, Status, Garland, HomeBar и GreenLine. Дубликаты Mtech со своими версиями официальных Jinsb/Lober26-пакетов заменены официальными записями.
- **SpringBoard Accents (xnucade) — xnucade.** Badge Tint, Low Battery Clock и Quiet Bar.
- **Jinsb (jond-ie.github.io/jinsb-repo) — Jond_ie и участники.** AppData, Bounce It! (идея Jake James), CleanLock, Edge Launcher, FaceSkip, Floating Dock, Icon Shapes, No App Library, No Camera Swipe, No Dock Background, No Home Bar, PullOver Pro (исходная версия c1d3r/Will Smillie, GPL-3.0), Tap to Lock, Triggr Lite, dotto+ (идея ConorTheDev и Mirac).
- **Lober26 (loberjailed.github.io/Lober26-Source) — Lober26 и участники.** DuoBar Ring, DuoBar Capsule, 2nd Clock Fix, DockPlus, AniTime (AniTime by yan; исходная концепция yandevelop; в Sileo-lite также используется Larp AnimeClock/FlexClock).
- **Ginsu / Cyanide — Ginsu.** KillControl Lite.
- **Island Source (rAze-ux/dynamic).** Island Topo.

Права и условия распространения каждого upstream-твика остаются за его авторами; порт не меняет лицензию исходного скрипта и не заявляет поддержку со стороны авторов. Для Jinsb-скриптов, использующих `hook`, `always` или постоянную фоновую работу, требуется отдельная проверка совместимости с рантаймом Sileo-lite.

Эти библиотеки распространяются на условиях собственных лицензий; уведомления находятся в их исходных пакетах.

## Важное уточнение

Sileo-lite — независимый проект HayaraLV. Названия и торговые марки третьих сторон принадлежат их владельцам. Ни один из перечисленных проектов и авторов не поддерживает Sileo-lite официально.
