# Sileo-lite v1.0.7 (build 25) — Локальный импорт .js, стабильный tab bar и авто-старт Runtime

> **Unsigned IPA и kernel-функции.** Приложенный IPA не подписан и не устанавливается обычным способом на заблокированный iPhone. Kernel R/W, RemoteCall и JS-твики могут перезапустить SpringBoard, вызвать kernel panic или потерю данных. Используйте тестовое устройство и backup.

**Поддержка:** устройства на **iOS 27.0–27.2.1**. Протестировано на **iPhone 14 Pro (iOS 27.2.1)**.

## Изменения в v1.0.7 (build 25)

- **Локальный импорт `.js`.** В меню `+` на вкладке Packages и в Settings появился выбор **JS / .deb / Cancel**. Локальный `.js` проходит тот же конвейер проверки, статического анализа, mocked-песочницы и транзакционной установки, что и JS-твики из репозиториев, и требует явного подтверждения перед установкой. `@param`-комментарии превращаются в настройки с пометкой WARNING.
- **Локальный импорт `.deb` сохранён.** Sileo-lite-пакеты с `SileoLite/manifest.json`, обычные Cyanide-style `.deb`, встроенный JSON и prefs поддерживаются как раньше. XZ и zstd по-прежнему не поддерживаются, maintainer-скрипты не выполняются.
- **Исправлена неотзывчивость нижнего tab bar.** LNPopupController оставлял полноэкранный `_popupShadowView` в иерархии после закрытия popup-бара; теперь он удаляется при скрытии popup и не может перехватывать нажатия на вкладки.
- **Исправлено выключение твиков после перезапуска.** Если после relaunch движок твика ещё не создан, выключение больше не ждёт переподключения RemoteCall: сохранённый флаг `enabled` сбрасывается сразу, и переключатель можно выключить без предварительного включения.
- **Опциональный авто-старт RemoteCall.** Добавлен переключатель **Auto-start RemoteCall on launch** в разделе Runtime (по умолчанию включён). Его можно отключить; старые `AppSettings` без этого поля декодируются совместимо.
- **Packages показывает только установленные пакеты.** Пакеты из репозиториев остаются внутри своих репозиториев до установки. Вкладка Search по-прежнему ищет по всему каталогу.
- **Сохранены ограничения:** нет Wishlist, встроенный репозиторий нельзя удалить, удаление репозитория требует подтверждения.

## Проверка

- Сборка 1.0.7 (`CFBundleVersion 25`) собрана и протестирована на физическом **iPhone 14 Pro (iOS 27.2.1)**: набор из **82 тестов** (0 ошибок, 13 пропущено), включая новые тесты локального `.js` импорта (`testLocalJavaScriptImportUsesDirectJavaScriptPipelineAndRequiresConfirmation`, `testLocalJavaScriptImportRejectsEmptyAndOversizedScripts`) и обратной совместимости `autoStartRemoteCall`.
- Артефакт релиза: `Sileo-lite-v1.0.7-unsigned.ipa` (SHA-256 в `Sileo-lite-v1.0.7-unsigned.ipa.sha256`).

Предыдущие изменения см. в [`Docs/RELEASE_NOTES_v1.0.6.md`](RELEASE_NOTES_v1.0.6.md), [`Docs/RELEASE_NOTES_v1.0.5.md`](RELEASE_NOTES_v1.0.5.md), [`Docs/RELEASE_NOTES_v1.0.4.md`](RELEASE_NOTES_v1.0.4.md), [`Docs/RELEASE_NOTES_v1.0.3.md`](RELEASE_NOTES_v1.0.3.md), [`Docs/RELEASE_NOTES_v1.0.2.md`](RELEASE_NOTES_v1.0.2.md), [`Docs/RELEASE_NOTES_v1.0.1.md`](RELEASE_NOTES_v1.0.1.md) и [`Docs/RELEASE_NOTES_v1.0.0.md`](RELEASE_NOTES_v1.0.0.md).
