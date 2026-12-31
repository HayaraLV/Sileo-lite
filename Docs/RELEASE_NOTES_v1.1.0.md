# Sileo-lite v1.1.0 (build 28) — live-слайдеры, стабильный inline-JS и Cyanide-твики

> **Unsigned IPA и kernel-функции.** Приложенный IPA не подписан и не устанавливается обычным способом на заблокированный iPhone. Kernel R/W, RemoteCall и JS-твики могут перезапустить SpringBoard, вызвать kernel panic или потерю данных. Используйте тестовое устройство и backup.

**Поддержка:** устройства на **iOS 27.0–27.2.1**. Протестировано на **iPhone 14 Pro (iOS 27.2.1)**.

## Изменения в v1.1.0 (build 28)

- **Параметры применяются вживую во время перетаскивания слайдера.** `SileoConfigViewController` сохраняет изменения с debounce 180 мс и не выходит из экрана; `AppModel.saveConfiguration` сначала обновляет уже запущенный движок через `TweakRuntimeManager.updateConfiguration` → `JSTweakEngine.updatePreferences`. Движок обновляет `__sl_pref_data`, инжектированные `@param`-переменные и вызывает `onPrefs`-обработчики без остановки/перезапуска JSContext. Все восемь native-визуалов и адаптированные Cyanide-твики с параметрами регистрируют `onPrefs(apply)`. Скрипты без `onPrefs` по-прежнему перезапускаются при сохранении.
- **`pref(key)` читает актуальные значения, а не захардкоженные при старте.** `JSTweakParams.compile` теперь генерирует `pref(key)` поверх `__sl_pref_data` с учётом типов `toggle`/`slider`/`number`/`text`/`color`/`picker`/`image`.
- **Удалена вкладка «Помочь в переводе Sileo-lite».** Секция `helpLocalize` убрана из обеих копий `LanguageSelectionViewController`, ключи `Help_Translate` удалены из всех `Localizable.strings` (37 файлов). Настройки языка содержат только системный язык и список языков.
- **Надёжнее inline-JS/Cyanide-совместимость.**
  - `views()` ищет окна через `connectedScenes.allObjects` → `windows`, затем `UIApplication.windows` и `keyWindow`, поэтому хуки и `views()` находят SpringBoard-представления на iOS 27.
  - `r_responds` принимает как имя селектора, так и hex-указатель `r_sel()`.
  - `hook` получает осмысленный `orig`: для `copyWithZone:` вызывается `copy`; ошибки RemoteCall отличаются от «no method» (`remote call failed resolving …` / `invalid receiver …`).
- **В репозиторий добавлены 5 адаптированных JS-твиков Cyanide/Lightsaber** (с авторством и версиями из MinePlayer16/Lightsaber): **Hide Dock 1.0.5**, **Dock Color 1.0.0**, **Hide Search Pill 1.0.6**, **Floating Icons 1.0.1**, **Dump Views 1.0.0**. Для Dock Color, Floating Icons и Dump Views параметры вынесены в `config` и поддерживают live-обновление. **Hide Home Bar не публикуется**: он использует `dz_zero_system_file_page`, который Sileo-lite намеренно блокирует статическим анализатором (VFS page zeroing отключён).
- **Документация и сайт обновлены:** `Docs/TWEAK_AUTHORING.md` описывает live `onPrefs`, `pref()` и Cyanide-твики; `site/welcome.json`, `site/featured.json`, `site/index.html`, `README.md` и `DemoTweaks/README.md` отражают 13 пакетов библиотеки.
- **Сохранены функции v1.0.9:** inline-JS runtime, редактируемая первая страница, локальный импорт `.js`/`.deb`, защита встроенного источника, очередь и подтверждения, все прежние визуалы.

## Проверка

- Debug-сборка 1.1.0 (`CFBundleVersion 28`) проверена на физическом **iPhone 14 Pro (iOS 27.2.1)**: **89 тестов выполнено, 0 ошибок, 13 opt-in live-тестов пропущено**.
- Добавлена регрессия `testLivePreferencesInvokeOnPrefsWithoutRestart`: проверяет обновление `pref()`, инжектированной глобальной переменной и вызов `onPrefs` без перезапуска движка.
- Все 13 `DemoTweaks/Sources/*/SileoLite/main.js` проверены парсером JavaScriptCore; `site/library.json` и `site/repo/Packages` пересобраны генератором.
- Артефакт релиза: `Sileo-lite-v1.1.0-unsigned.ipa` (SHA-256 в `Sileo-lite-v1.1.0-unsigned.ipa.sha256`).

Предыдущие изменения см. в [`Docs/RELEASE_NOTES_v1.0.9.md`](RELEASE_NOTES_v1.0.9.md), [`Docs/RELEASE_NOTES_v1.0.8.md`](RELEASE_NOTES_v1.0.8.md), [`Docs/RELEASE_NOTES_v1.0.7.md`](RELEASE_NOTES_v1.0.7.md), [`Docs/RELEASE_NOTES_v1.0.6.md`](RELEASE_NOTES_v1.0.6.md), [`Docs/RELEASE_NOTES_v1.0.5.md`](RELEASE_NOTES_v1.0.5.md), [`Docs/RELEASE_NOTES_v1.0.4.md`](RELEASE_NOTES_v1.0.4.md), [`Docs/RELEASE_NOTES_v1.0.3.md`](RELEASE_NOTES_v1.0.3.md), [`Docs/RELEASE_NOTES_v1.0.2.md`](RELEASE_NOTES_v1.0.2.md), [`Docs/RELEASE_NOTES_v1.0.1.md`](RELEASE_NOTES_v1.0.1.md) и [`Docs/RELEASE_NOTES_v1.0.0.md`](RELEASE_NOTES_v1.0.0.md).
