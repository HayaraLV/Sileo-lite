# Sileo-lite v1.0.1 (build 19)

> **Unsigned IPA и kernel-функции.** Приложенный IPA не подписан и не устанавливается обычным способом на заблокированный iPhone. Kernel R/W, RemoteCall и JS-твики могут перезапустить SpringBoard, вызвать kernel panic или потерю данных. Используйте тестовое устройство и backup.

**Поддержка:** все устройства на **iOS 27.0–27.2.1**. Протестировано на **iPhone 16 Pro и iPhone 14 Pro (оба на iOS 27.2.1)**.

## Изменения в v1.0.1 (build 19)

- **Новое меню Runtime в профиле (вкладка «Избранные»).** В [SettingsViewController.swift](../Sileo-lite/SileoUIKit/UI/SettingsViewController/Root/SettingsViewController.swift) секция **Runtime** переработана в три отдельные строки (`SileoLiteRuntimeRowCell`):
  - **Kernel R/W:** отображает статус, `Base` / `Slide` после инициализации, кнопку **Start** / **Retry**, а во время работы `ds_run()` — спиннер, текст текущего этапа, проценты и живой `UIProgressView`.
  - **RemoteCall:** отображает статус подключения и `SpringBoard PID`, а также кнопку **Connect** / **Retry** (доступна после готовности Kernel R/W).
  - **Start Runtime:** кнопка **Start All** для запуска `Kernel R/W + RemoteCall` в один тап с отображением шага (`Step 1/2` / `Step 2/2`) и прогресса.
- **Проверка.** Debug build 19 собран, установлен и запущен на физическом iPhone 14 Pro. Release build 19 (`1.0.1`, `CFBundleVersion 19`) собран без подписи; IPA проверен `unzip -t`, внутри `arm64`-бинарь, `0` `.deb`.

Предыдущие изменения см. в [`Docs/RELEASE_NOTES_v1.0.0.md`](RELEASE_NOTES_v1.0.0.md).
