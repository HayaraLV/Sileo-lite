# Sileo-lite v1.0.9 (build 27) — inline-JS рантайм и обновляемая первая страница

> **Unsigned IPA и kernel-функции.** Приложенный IPA не подписан и не устанавливается обычным способом на заблокированный iPhone. Kernel R/W, RemoteCall и JS-твики могут перезапустить SpringBoard, вызвать kernel panic или потерю данных. Используйте тестовое устройство и backup.

**Поддержка:** устройства на **iOS 27.0–27.2.1**. Протестировано на **iPhone 14 Pro (iOS 27.2.1)**.

## Изменения в v1.0.9 (build 27)

- **Inline-JS API теперь реально исполняются.** Добавлен полный совместимый слой для скриптов из inline-script источников: `cls()` и `views()` возвращают прокси-объекты SpringBoard; вызовы методов (`obj.sel(...)`, `obj['sel'](...)`, `obj.call('sel', ...)`) уходят через типизированный NSInvocation-мост RemoteCall с поддержкой селекторов `foo:bar:`, массивов, строк, чисел, bool и структурных возвратов. Ошибки моста возвращаются в JS как исключения, а не молча теряются.
- **Жизненный цикл и таймеры.** `onPrefs`, `onSwitch`, `after(seconds, fn)`, `every(seconds, fn)` (возвращает функцию остановки), `whenGone`, `hook`/`always` и `device` доступны в JS. `stop()` вызывает `onSwitch(false)`, выполняет отложенные `whenGone`, затем `on_cleanup`; таймеры и polling-наблюдатели корректно отменяются при выключении/смене параметров.
- **`pref(key)` с типами из `prefs[]`.** В inline-JS `pref` возвращает boolean/number/string согласно типу поля, а для отсутствующего ключа — `undefined`; `log(...)` принимает несколько аргументов.
- **Анализатор и песочница обновлены.** Новые runtime API распознаются без ложных `js.unknown-function`; динамические селекторы `hook`/`.call()` проверяются, таймеры `after`/`every` анализируются, а mock-песочница исполняет прокси-вызовы и новые API без RemoteCall.
- **Первая страница — живой канал контента.** `site/featured.json` дополнен стартовыми объявлениями о поддержке inline-JS и редактируемой ленте; содержимое по-прежнему обновляется в main-ветке без пересборки приложения. Встроенный fallback и кеш в UserDefaults обновлены.
- **Сохранены функции v1.0.8:** локальный импорт `.js` / `.deb`, исправления tab bar и переключателей, опциональный авто-старт RemoteCall, вкладка Packages только с установленными, отсутствие Wishlist, защита встроенного репозитория и подтверждение его удаления, авто-пере-пин inline-script фидов.

## Проверка

- Debug-сборка 1.0.9 (`CFBundleVersion 27`) проверена на физическом **iPhone 14 Pro (iOS 27.2.1)**: **88 тестов выполнено, 0 ошибок, 13 opt-in live-тестов пропущено**.
- Добавлены регрессии для runtime-prelude (`cls`, `views`, `hook`, `onPrefs`, `onSwitch`, `after`, `every`, `whenGone`, `device`), типизированного `pref`, таймеров в секундах и mock-песочницы.
- Артефакт релиза: `Sileo-lite-v1.0.9-unsigned.ipa` (SHA-256 в `Sileo-lite-v1.0.9-unsigned.ipa.sha256`).

Предыдущие изменения см. в [`Docs/RELEASE_NOTES_v1.0.8.md`](RELEASE_NOTES_v1.0.8.md), [`Docs/RELEASE_NOTES_v1.0.7.md`](RELEASE_NOTES_v1.0.7.md), [`Docs/RELEASE_NOTES_v1.0.6.md`](RELEASE_NOTES_v1.0.6.md), [`Docs/RELEASE_NOTES_v1.0.5.md`](RELEASE_NOTES_v1.0.5.md), [`Docs/RELEASE_NOTES_v1.0.4.md`](RELEASE_NOTES_v1.0.4.md), [`Docs/RELEASE_NOTES_v1.0.3.md`](RELEASE_NOTES_v1.0.3.md), [`Docs/RELEASE_NOTES_v1.0.2.md`](RELEASE_NOTES_v1.0.2.md), [`Docs/RELEASE_NOTES_v1.0.1.md`](RELEASE_NOTES_v1.0.1.md) и [`Docs/RELEASE_NOTES_v1.0.0.md`](RELEASE_NOTES_v1.0.0.md).
