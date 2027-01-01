# Developer Studio (RRC, build 50)

Статус: **Ultimate Pro MVP, build 50**. Доступ открывается capability `developer-studio`; владелец получает её по owner-лицензии. Без лицензии пункт показывает требование Ultimate Pro.

## Вход

Основной вход — отдельная нижняя вкладка **Develop** (иконка молотка) рядом с Featured, Sources, Packages и Search. С build 50 она появляется, если лицензия содержит capability `developer-studio`; DeveloperMode для неё больше не требуется. При отзыве/отсутствии capability или при срабатывании `AppIntegrityGuard` вкладка исчезает. Вкладка обновляется при запуске и по notifications `DeveloperMode`/`UltimateAccess.changedNotification`. В build 50 исправлен краш при первом открытии вкладки.

Старый путь **Settings → Sileo-lite → Developer Mode → Developer Studio** сохранён как второй вход; он по-прежнему показывается только при включённом Developer Mode, но требует ту же capability `developer-studio`. Тот же редактор и сборка `.deb` открываются в обоих местах.

Окно показывает локальные проекты. Проект — папка в `Application Support/SileoLite/developer-projects/`.

## Что уже работает

1. **New Tweak Project** — создаёт папку с `SileoLite/manifest.json` и `SileoLite/main.js`.
2. **Структура проекта** — все папки и файлы показываются относительными путями.
3. **New File** — добавляет текстовый файл по относительному пути (например `SileoLite/helper.js`). Выход за пределы проекта (`..`, абсолютный путь) запрещён.
4. **Editor** — редактирование UTF-8 файлов моноширинным шрифтом, кнопка **Save**. Для `manifest.json` перед записью проверяется валидность JSON.
5. **Build .deb** — собирает настоящий `ar + control.tar + data.tar` `.deb` из всех файлов проекта, кладёт его в `Documents` и открывает системный Share sheet. Пакет можно передать или импортировать через **Import Local .deb**.

Шаблон проекта:

- `schemaVersion: 1`, `runtime: javascript`, `activation: persistent`;
- `background: restore`;
- `entryPoint: SileoLite/main.js`;
- `supportedBuilds: [">=45"]`;
- пустой `config` (параметры добавляются в manifest вручную).

## Ограничения MVP

- Нет live-preview и автоматического включения собранного пакета. Сборка только экспортирует `.deb`; установка идёт обычным локальным импортом с подтверждением.
- Нет визуального редактора manifest/config и менеджера зависимостей.
- Редактор текстовый; бинарные файлы не открываются. Максимум одного файла при редактировании — 1 MiB.
- Сборка упаковывает файлы проекта как есть. Внешние `.dylib` и native plugin SDK в этом экране не поддерживаются.
- Проекты хранятся только на устройстве. Облачный backup/team-функции — место для будущих Ultimate-функций.
- Проверка JavaScript ограничена тем, что скрипт не исполняется до установки. `manifest.json` проверяется как JSON и при установке/запуске штатными проверками.
- Нельзя вручную менять файлы установленного пакета через этот экран: проекты изолированы от `installed/`, чтобы не ломать SHA-256/транзакции.

## Ultimate-разделение

`developer-studio` — платная capability. В будущем Premium может добавить:

- live-preview в изолированном окне;
- server-side сборку/подпись пакетов;
- облачные проекты и совместное редактирование;
- проверку на реальном устройстве по кнопке (с подтверждением).

Сейчас эти функции не реализованы и не должны выдаваться за готовые.

## Сборка

Пакет собирается через `InlineDebBuilder.build(manifest:payload:)`. `control` берёт id/version/name/author/summary из manifest, `Architecture: iphoneos-arm64`, `Depends: firmware (>= minIOS)` и `manifest.depends` в одной строке. Payload включает все файлы проекта; `SileoLite/manifest.json` не дублируется.
