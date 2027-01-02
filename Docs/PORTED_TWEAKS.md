# Ported Jinsb/Cyanide tweaks

Статус: **Tester Build 2.3.7 (build 67), device-only**. 45 портированных пакетов собраны в стандартные `.deb`, добавлены в базовый репозиторий и опубликованы в `gh-pages`; весь репозиторий — **59 пакетов** (45 портов + 13 встроенных визуалов, включая Cylinder 2.0.0 и Liquid Glass (Solarium), + Cask 3). Порты требуют Sileo-lite build **>=45** (`supportedBuilds`), Cylinder — `>=49`, Cask 3 — `>=66`, Liquid Glass (Solarium) — `>=67`. Это не публикация IPA.

Импорт выполнен `Tools/import_external_tweaks.py` из указанных пользователем источников. SHA-256, опубликованные upstream-индексами, проверены при импорте; остальные хэши зафиксированы в `DemoTweaks/Sources/Ports/port-index.json`. Манифесты и `prefs` переведены в нативный формат Sileo-lite. Два скрипта (`local.lineageqs`, `springboardaccents.badgetint`) получили семантически эквивалентные синтаксические правки для Esprima 4 (object spread → `Object.assign`, optional catch binding → `catch (error)`); исходные и итоговые SHA-256 сохранены в provenance. В build 50 два порта **DuoBar Capsule/Ring** (Lober26, версия 1.1.1) получили локальную совместимую правку поиска Wi‑Fi-значка iOS 26/27 (`STUIStatusBarImageView`); SHA-256 обновлены в `port-index.json`. Capsule проверен на устройстве, Ring — нет.

## Ограничение совместимости

Это **порты упаковки и метаданных**, а не нативный Jinsb-рантайм. Sileo-lite выполняет JavaScript в своём процессе через RemoteCall. Jinsb-скрипты, которым нужны настоящие SpringBoard-хуки, `always` или постоянная работа после ухода приложения в фон, могут работать частично или не работать: `hook` в Sileo-lite сейчас polling-адаптер, `always` — совместимый stub. Проверка на живом устройстве для этих 45 пакетов не проводилась; каждый пакет нужно проверять через **Live Sandbox** и вручную.

## Источники

| Источник | URL | Уникальных пакетов |
|---|---|---:|
| Ginsu / Cyanide | https://noahlittle.net/cyanide/repotweaks.json | 1 |
| Nexium | https://nexiumdevv.github.io/nexium-repo/ | 7 |
| Jinsb | https://jond-ie.github.io/jinsb-repo | 15 |
| Lober26 | https://loberjailed.github.io/Lober26-Source/ | 5 |
| Island Source | https://github.com/rAze-ux/dynamic | 1 |
| Mtech Source | https://github.com/iosfreeM/Reposss | 5 |
| LumiRepo (ya-ebal) | https://repo.ya-ebal.mom/ | 8 |
| SpringBoard Accents | https://xnucade.github.io/springboard-accents | 3 |

## Пакеты

| Пакет | ID | Версия | Источник | Раздел | Config | API |
|---|---|---:|---|---|---:|---|
| KillControl Lite | com.ginsu.killcontrol-lite | 1.0.0 | Ginsu / Cyanide | Tweaks | 1 | — |
| Island Topo | com.local.islandbreath | 2.6 | Island Source | Island | 6 | hook, pref, whenGone |
| AppData | com.johndie.appdata | 1.1.1 | Jinsb | Home Screen | 2 | hook, pref, whenGone |
| Bounce It! | com.johndie.bounceit | 1.0.1 | Jinsb | Home Screen | 1 | pref |
| CleanLock | com.johndie.cleanlock | 1.1.1 | Jinsb | Lock Screen | 4 | always, hook, pref |
| dotto+ | com.johndie.dotbadges | 1.2.0 | Jinsb | Home Screen | 2 | hook, pref |
| Edge Launcher | com.johndie.edgelauncher | 1.1.1 | Jinsb | Apps | 6 | hook, pref, whenGone |
| FaceSkip | com.johndie.faceskip | 1.0.0 | Jinsb | Lock Screen | 4 | hook, pref |
| Floating Dock | com.johndie.floatingdock | 1.1.0 | Jinsb | Home Screen | 4 | hook, pref, whenGone |
| Icon Shapes | com.johndie.iconshapes | 1.0.3 | Jinsb | Home Screen | 2 | always, hook, pref |
| No App Library | com.johndie.noapplibrary | 1.0.0 | Jinsb | Home Screen | 0 | always |
| No Camera Swipe | com.johndie.nocameraswipe | 1.0.0 | Jinsb | Lock Screen | 0 | always |
| No Dock Background | com.johndie.nodockbackground | 1.0.0 | Jinsb | Home Screen | 0 | hook, whenGone |
| No Home Bar | com.johndie.nohomebar | 1.1.0 | Jinsb | Home Screen | 0 | hook |
| PullOver Pro | com.johndie.pulloverpro | 1.1.2 | Jinsb | System | 13 | hook, pref, whenGone |
| Tap to Lock | com.johndie.taptolock | 1.0.0 | Jinsb | Home Screen | 0 | hook, whenGone |
| Triggr Lite | com.johndie.triggrlite | 1.0.6 | Jinsb | System | 19 | hook, pref, whenGone |
| AniTime | com.lober26.anitime | 0.1.3 | Lober26 | Lock Screen | 7 | pref, whenGone |
| 2nd Clock Fix | com.lober26.clockfix | 1.0.0 | Lober26 | Status Bar | 2 | hook, pref |
| DockPlus | com.lober26.dockplus | 0.1.1 | Lober26 | Home Screen | 2 | hook, pref |
| DuoBar Capsule | com.lober26.duobar.capsule | 1.1.1 | Lober26 | Status Bar | 7 | hook, pref, whenGone |
| DuoBar Ring | com.lober26.duobar.ring | 1.1.1 | Lober26 | Status Bar | 7 | hook, pref, whenGone |
| FlexClock | local.flexclock | 0.3 | LumiRepo (ya-ebal) | Lock Screen | 13 | hook, pref, whenGone |
| Glass Island | local.glassisland | 0.8 | LumiRepo (ya-ebal) | SpringBoard | 6 | hook, pref |
| Gravity | local.gravity | 0.2 | LumiRepo (ya-ebal) | SpringBoard | 9 | pref, whenGone |
| Icon Shapes | local.iconshapes | 0.3 | LumiRepo (ya-ebal) | SpringBoard | 3 | hook, pref |
| iPad Dock | local.ipaddock | 0.3 | LumiRepo (ya-ebal) | SpringBoard | 3 | always, pref |
| Island Glow | local.islandglow | 0.2 | LumiRepo (ya-ebal) | SpringBoard | 6 | hook, pref |
| LineageQS | local.lineageqs | 0.3 | LumiRepo (ya-ebal) | Control Center | 0 | hook, whenGone |
| Snow & Rain | local.snowrain | 0.2 | LumiRepo (ya-ebal) | Fun | 11 | hook, pref, whenGone |
| Mtech Garland | com.mtech.garland | 1.2.0 | Mtech Source | Lock Screen | 5 | pref |
| Mtech GreenLine | com.mtech.greenline | 1.1.0 | Mtech Source | Пранки | 5 | pref |
| Mtech HomeBar | com.mtech.homebar | 1.6.0 | Mtech Source | System | 4 | hook, pref |
| Mtech Snow | com.mtech.snow | 1.5.0 | Mtech Source | Home & Lock Screen | 5 | pref |
| Mtech Status | com.mtech.status | 2.0.0 | Mtech Source | Status Bar | 6 | hook, pref |
| Sileo-lite Visual: DuoIcons | com.hayaralv.demo.duoicons | 1.0.2 | Nexium | Status Bar | 8 | — |
| BannerDrop | com.nexium.bannerdrop | 1.0.0 | Nexium | Notifications | 3 | hook, pref |
| ControlCenterHUD | com.nexium.cchud | 1.3.0 | Nexium | Control Center | 16 | hook, pref |
| HomeBar | com.nexium.homebar | 1.1.1 | Nexium | Home Screen | 11 | hook, pref, whenGone |
| NotifyPop | com.nexium.notifypop | 1.0.0 | Nexium | Notifications | 3 | hook, pref |
| SuckClose | com.nexium.suckclose | 1.0.3 | Nexium | App Switcher | 7 | hook, pref |
| SwitcherPop | com.nexium.switcherpop | 1.0.2 | Nexium | App Switcher | 3 | hook, pref |
| Badge Tint | springboardaccents.badgetint | 0.2.1 | SpringBoard Accents | Home Screen | 1 | pref, whenGone |
| Low Battery Clock | springboardaccents.lowbatteryclock | 0.1.1 | SpringBoard Accents | Status Bar | 1 | pref |
| Quiet Bar | springboardaccents.quietbar | 0.1.1 | SpringBoard Accents | Status Bar | 1 | pref |

Названия пакетов и версии видны в репозитории; полный список с исходными URL и хэшами — в `DemoTweaks/Sources/Ports/port-index.json`. Лицензии и авторы upstream указаны в [`CREDITS.md`](CREDITS.md); исходники сохраняют авторские комментарии.

## Проверка

- Импорт: все доступные upstream SHA-256 совпали, дубликаты сведены по ID (официальный Jinsb/Lober26 приоритетнее зеркала Mtech).
- Сборка: `Tools/build_library_site.py` собирает по `.deb` на пакет и пересчитывает `site/repo/Packages`, `library.json` и страницу репозитория.
- Live-тесты: требуют разблокированного устройства и отдельного запуска; автотест-раннер поверх активного RemoteCall запрещён (см. `TESTING.md`).
