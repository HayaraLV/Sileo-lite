# Sileo-lite

Публичный репозиторий **документации и инструкций** Sileo-lite для iOS 27.0–27.2.1.

Исходный код приложения, Xcode-проект, тесты, внутренние сборки, IPA, серверные ключи и закрытые бэкапы в этом репозитории не публикуются. Текущая сборка **2.0.0 RRC (build 50)** распространяется только на устройство владельца, здесь не выкладывается.

## RRC (build 50) — backend bugfix/speed

- **Быстрое включение твиков.** Settle переведён на `mode=2` (async-only, как в Cyanide); обычные RemoteCall-вызовы больше не ждут 50 мс. DuoBar больше не зависает на старте, включение занимает 1–2 секунды; Cylinder применяет эффект сразу.
- **Конфигурация без зависаний.** Слайдеры больше не применяются live во время перетаскивания — изменения сохраняются только по кнопке Save. Save не включает, не останавливает и не перезапускает твик; если у скрипта есть `onPrefs`, значения применяются без рестарта, иначе — при следующем включении. Ожидание ответа ограничено одноразовым 4-секундным watchdog; поздний callback игнорируется.
- **Develop.** Устранён краш при выборе вкладки. Вкладка появляется по capability `developer-studio` без обязательного Developer Mode; Settings-вход Developer Studio по-прежнему показывается при включённом Developer Mode.
- **Ultimate и tint.** Строка Ultimate Access обновляется сразу после импорта лицензии. Tint tab bar и нижних кнопок Featured применяется без перезапуска приложения.
- **Restart + Respring.** В Settings → Runtime добавлена кнопка с destructive-подтверждением: она останавливает твики, освобождает RemoteCall/libkrw, запускает respring и автоматически поднимает Runtime после respring или при следующем запуске. Live-проверка: teardown `ok=true`, затем `Auto-starting Runtime after restart + respring`.
- **DuoBar Capsule/Ring 1.1.1.** iOS 27 рисует Wi‑Fi через `STUIStatusBarImageView`; оба порта теперь находят его. Live на Capsule: `wifi=3 cell=2 display=Wi-Fi`.
- **Roadmap.** Для пользователей Ultimate запланирован отдельный Overlay-твик для управления твиками; в build 50 он ещё не реализован.
- **Проверка.** `build-for-testing` и test-run на iPhone 14 Pro: **123 теста, 13 opt-in live пропущены, 0 падений**. В `systemCrashLogs` 81 panic-файл (79 panic-full); после build 49 добавились два panic, один из которых вызван ошибкой тестовой процедуры (`--terminate-existing` при активном RemoteCall), а не кодом build 50. Три watchdog-отчёта SpringBoard относятся к системному deadlock HIDDriverKit.
- **Библиотека:** [hayaralv.github.io/Sileo-lite/repo/](https://hayaralv.github.io/Sileo-lite/repo/) — **57 пакетов**; DuoBar Capsule/Ring обновлены до 1.1.1. Cylinder требует build `>=49`, прежние порты и SpringBoard Layout/Floating Dock/MilkyWay — `>=45`.

## RRC (build 49)

- **Cylinder 2.0.0 — полный порт движка Jinsb/ios-cylinder.** 71 эффект перелистывания страниц Home Screen (9 встроенных + 62 Lua-скрипта), встроенный Lua 5.5.1 и 74-записный script bundle. Движок сам запекает эффект в Core Animation keyframes и устанавливает их в SpringBoard через RemoteCall/`UIUpdateLink`; код в SpringBoard не внедряется. Пакет `com.hayaralv.demo.cylinder` требует build `>=49`. Live проверены **Cube** и Lua **ViktorX11/Turn**; остальные 69 эффектов на устройстве по отдельности не проверялись.
- **Safe Mode стал честнее.** Отчёт теперь показывает последнюю операцию с твиком и отдельный список до 12 недавно активных/затронутых твиков. Последняя операция не выдаётся за доказанную причину сбоя; старые записи без кандидатов не переписываются.
- **Защита от отладки/подмены.** `AppIntegrityGuard` выставляет `PT_DENY_ATTACH` и проверяет трассировку, DYLD-инъекцию, XCTest-окружение, загруженные образы и известные пути frida/substrate/ellekit. При срабатывании отзываются платные Ultimate capabilities, бесплатное управление пакетами остаётся. Это tamper resistance, **не** абсолютная защита от дампа/декрипта и kernel-level патчинга.
- **Отдельная DEV-вкладка Develop.** Появляется только при включённом Developer Mode и capability `developer-studio`; внутри проекты, редактор и сборка `.deb`. Вкладка обновляется при старте и по notifications, скрывается при отзыве прав; вход через Settings сохранён.
- **Проверка.** `build-for-testing`, подписанные Debug- и Release-сборки проходят. На iPhone 14 Pro: **121 тест, 13 opt-in live пропущены, 0 падений**; live подтверждены owner-лицензия (все 4 capability), `compromised=false`, Cylinder Cube/Turn apply+stop, Develop только при Developer Mode + capability, скрытие вкладки при tamper и `RemoteCall suspended for background`. В `systemCrashLogs` 79 panic-файлов (77 panic-full), последний — 2027-01-01 18:20:57; после build 49 новых нет.
- **Библиотека:** [hayaralv.github.io/Sileo-lite/repo/](https://hayaralv.github.io/Sileo-lite/repo/) — **57 пакетов** (12 встроенных визуалов + 45 портов). Cylinder 2.0.0 требует build `>=49`; SpringBoard Layout, Floating Dock, MilkyWay и 45 портов — `>=45`.
- **RRC-база:** диапазоны `supportedBuilds`, подписанные device-bound Ultimate-лицензии без публичного UUID-allowlist, Developer Studio (Ultimate Pro) и JITGlassUI на RemoteCall-мосте. Настоящего SpringBoard/SPTM-загрузчика и Jinsb assembly-runtime нет; `always`/глобальный `filter` и настоящие хуки SpringBoard не реализованы полностью, Glass Island и часть `sbh_*` API остаются ограниченными.

## Документация

- [Руководство разработчика твиков](Docs/TWEAK_AUTHORING.md)
- [Фоновые интерактивные оверлеи](Docs/BACKGROUND_OVERLAYS.md)
- [Ultimate и лицензирование](Docs/ULTIMATE_ACCESS.md)
- [Developer Studio](Docs/DEVELOPER_STUDIO.md)
- [Портированные Jinsb/Cyanide-твики](Docs/PORTED_TWEAKS.md)
- [Архитектура и границы](Docs/ARCHITECTURE.md)
- [Проверка и безопасный live-процесс](Docs/TESTING.md)
- [MilkyWay](Docs/MILKYWAY.md)
- [Native plugins ABI 1](Docs/NATIVE_PLUGINS.md)
- [Дорожная карта](Docs/ROADMAP.md)
- [Изменения](CHANGELOG.md)
- [Авторы и лицензии](Docs/CREDITS.md)

## Ссылки

- Публичная библиотека: [hayaralv.github.io/Sileo-lite/](https://hayaralv.github.io/Sileo-lite/)
- Публичный релиз старой ветки: [v1.3.0 (build 34)](https://github.com/HayaraLV/Sileo-lite/releases/tag/v1.3.0)

## Безопасность

В публичных файлах нет сырых UUID устройств, приватных ключей подписи, платёжных секретов или действующих license-токенов. Ultimate-лицензии проверяются подписью Ed25519 и привязаны к установке; публичный ключ проверки не позволяет выпускать лицензии. Исходники и signing key хранятся отдельно.

Не устанавливайте неподписанные IPA из старых релизов на основное устройство. Kernel R/W, RemoteCall и визуальные твики могут привести к panic/перезагрузке; используйте тестовое устройство и резервную копию. Cylinder и 45 Jinsb-портов — разные вещи: полноценный движок Cylinder не означает полноценную совместимость всех Jinsb-скриптов.
