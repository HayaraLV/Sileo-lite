# Sileo-lite v1.0.8 (build 26) — Lober26 inline-твики и авто-подтверждение очереди

> **Unsigned IPA и kernel-функции.** Приложенный IPA не подписан и не устанавливается обычным способом на заблокированный iPhone. Kernel R/W, RemoteCall и JS-твики могут перезапустить SpringBoard, вызвать kernel panic или потерю данных. Используйте тестовое устройство и backup.

**Поддержка:** устройства на **iOS 27.0–27.2.1**. Протестировано на **iPhone 14 Pro (iOS 27.2.1)**.

## Изменения в v1.0.8 (build 26)

- **Исправлена загрузка и установка твиков Lober26.** Inline-script JSON-источники (`packages[].script`) теперь пере-пинят изменившийся unsigned digest так же, как встроенная библиотека. Раньше после обновления `stable.json` пользовательский источник навсегда оставался `indexChangedSincePin` → `Unknown`, и установка отклонялась политикой, а авто-применение очереди выглядело неработающим. Остальные пользовательские источники по-прежнему требуют проверки при смене digest.
- **Лимит размера inline-script feed.** Отдельный лимит 16 MiB для JSON-лент со встроенными скриптами (при прежнем лимите 512 KiB на один скрипт и 512 KiB для Cyanide `tweaks[]` URL-лент). Это позволяет обновлять многотвиковые Lober26-style ленты.
- **Dynamic dispatch helper больше не блокирует установку.** Вызов вида `obj[method]()` в helper-обёртке теперь отмечается как medium finding, а не high: он не выполняет произвольный код и не обходит границу runtime API, как `eval` или динамический селектор RemoteCall. `eval`, динамические селекторы `r_msg2`/`r_sel`, VFS-zeroing и остальные critical/high правила не изменены.
- **Авто-подтверждение очереди работает для Lober26.** После пере-пина пакеты из inline-ленты получают Trusted (кроме Blocked), поэтому и `Auto Complete Queue` в queue-режиме, и прямое применение в `Package card switches` проходят без ручного подтверждения там, где раньше транзакция отклонялась как Unknown/Suspicious.
- **Сохранены функции v1.0.7:** локальный импорт `.js` / `.deb` с `+`-меню, исправления tab bar и переключателей после relaunch, опциональный авто-старт RemoteCall, вкладка Packages только с установленными, отсутствие Wishlist, защита встроенного репозитория и подтверждение удаления.

## Проверка

- Сборка 1.0.8 (`CFBundleVersion 26`) протестирована на физическом **iPhone 14 Pro (iOS 27.2.1)**: **84 теста**, 0 ошибок, 13 пропущено. Добавлены регрессии `testInlineTweakFeedRepinsChangedIndexAndInstallsComputedHelper` и `testComputedMemberHelperIsMediumRiskNotHighRisk`.
- Дополнительно проверена живая лента `https://loberjailed.github.io/Lober26-Source/stable.json`: все 5 пакетов (DuoBar Ring/Capsule, 2nd Clock Fix, DockPlus, AniTime) инспектируются как Trusted и проходят транзакцию с политикой по умолчанию.
- Артефакт релиза: `Sileo-lite-v1.0.8-unsigned.ipa` (SHA-256 в `Sileo-lite-v1.0.8-unsigned.ipa.sha256`).

Предыдущие изменения см. в [`Docs/RELEASE_NOTES_v1.0.7.md`](RELEASE_NOTES_v1.0.7.md), [`Docs/RELEASE_NOTES_v1.0.6.md`](RELEASE_NOTES_v1.0.6.md), [`Docs/RELEASE_NOTES_v1.0.5.md`](RELEASE_NOTES_v1.0.5.md), [`Docs/RELEASE_NOTES_v1.0.4.md`](RELEASE_NOTES_v1.0.4.md), [`Docs/RELEASE_NOTES_v1.0.3.md`](RELEASE_NOTES_v1.0.3.md), [`Docs/RELEASE_NOTES_v1.0.2.md`](RELEASE_NOTES_v1.0.2.md), [`Docs/RELEASE_NOTES_v1.0.1.md`](RELEASE_NOTES_v1.0.1.md) и [`Docs/RELEASE_NOTES_v1.0.0.md`](RELEASE_NOTES_v1.0.0.md).
