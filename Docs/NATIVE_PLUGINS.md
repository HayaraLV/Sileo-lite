# Sileo-lite: сторонние `.dylib` и native plugin ABI 1


> [!WARNING]
> **iOS 18+ / iOS 27:** `dlopen` of a packaged `.dylib` from the app data container is rejected by library validation with `code signature invalid`, even when the library is signed with the same Apple Development certificate as the host. ABI 1 can validate and install the package, but cannot load that out-of-bundle library on this OS. Cask 3 therefore runs as a compiled-in engine behind its schema-2 package; the ABI 1 loader remains groundwork for a future injected loader. This was observed on iPhone 14 Pro / iOS 27.2.1 with build 66.

Статус: экспериментальная закрытая возможность. Это **не** загрузка Cydia/MobileSubstrate-твиков в SpringBoard. В ABI 1 библиотека выполняется внутри процесса Sileo-lite, не требует Kernel R/W или RemoteCall и не использует SPTM.

## Что работает

- Один `.dylib` в пакете, запись в `SileoLite/Plugins/`, явный manifest schema 2.
- Версионируемый C ABI 1: `start`, `stop`, логирование и чтение app-local config.
- Включение и выключение пользователем в карточке пакета, в том числе через **All On / All Off**.
- Совместимость с существующим Swift/ObjC-кодом приложения и его framework-зависимостями.
- Safety: пакет после установки/обновления выключен; пользователь включает его отдельно. Включённый плагин восстанавливается при обычном следующем запуске, а аварийное завершение обрабатывает существующий Safe Mode.

## Чего пока нет

- Загрузки в SpringBoard, перехвата методов SpringBoard, Substrate/ElleKit-совместимости.
- Патчей ядра, обхода AMFI/code signing, SPTM.
- Автоматической распаковки готовых Cydia/Sileo `.deb` с MobileSubstrate `.dylib`. Им нужен формат Sileo-lite и этот ABI; при необходимости код портируется отдельно.
- Универсальных (fat) библиотек, зависимых `.dylib` внутри пакета и вспомогательных исполняемых файлов.
- Настоящей изоляции: плагин имеет права процесса Sileo-lite и может уронить приложение. Падение нельзя перехватить внутри процесса; журнал сбоев и Safe Mode сработают при следующем запуске.
- Полноценного статического анализа нативного кода. Проверяются структура Mach-O, hashes, manifest и ABI, но не поведение плагина.

## Manifest

Пакет должен содержать `SileoLite/manifest.json` (**schema 2**), `type: "native_plugin"`, `activation: "persistent"`. `entryPoint` обязан указывать на `.dylib` в `SileoLite/`. `files` должен содержать SHA-256 всех payload-файлов, включая библиотеку.

```json
{
  "schemaVersion": 2,
  "id": "com.example.hello",
  "name": "Hello Native Plugin",
  "version": "1.0.0",
  "author": "Example Developer",
  "summary": "Example in-process plugin",
  "runtime": "native-library",
  "activation": "persistent",
  "background": "restore",
  "entryPoint": "SileoLite/Plugins/HelloPlugin.dylib",
  "min_ios": "26.0",
  "max_ios": "27.2.1",
  "type": "native_plugin",
  "supported_chips": ["A16", "A17", "A18"],
  "plugin": {
    "abi": 1,
    "mode": "in-process",
    "entrySymbol": "sileolite_plugin_entry"
  },
  "files": {
    "SileoLite/Plugins/HelloPlugin.dylib": "<sha256>"
  },
  "config": [
    { "key": "label", "title": "Label", "type": "text", "defaultValue": "Hello" }
  ]
}
```

`SileoLite/manifest.json` не входит в `files`. Если `plugin.mode` не `in-process`, ABI не 1, тип не `native_plugin` или в payload есть второй исполняемый/библиотечный объект, проверка блокирует установку. Обычный `.deb` без manifest не может стать native plugin.

## C ABI

Заголовок: [`Sileo-lite/Bridge/SileoLitePlugin.h`](../Sileo-lite/Bridge/SileoLitePlugin.h). Экспортируемый символ по умолчанию — `sileolite_plugin_entry`, он возвращает `const SileoLitePluginDescriptor *`.

Минимальные требования к descriptor:

- `abi_version == SILEOLITE_PLUGIN_ABI_VERSION` (1);
- `struct_size >= sizeof(SileoLitePluginDescriptor)`;
- `mode == SILEOLITE_PLUGIN_MODE_IN_PROCESS`;
- `plugin_id` и `plugin_version` совпадают с id/version пакета;
- `start` и `stop` не `NULL`; `start` возвращает 0 при успехе.

`start(host, state)` и `stop(state)` вызываются на главном потоке. `SileoLitePluginHost` даёт:

- `log(user_data, level, message)`: 0 error, 1 warning, 2 info, 3 debug; сообщения попадают в Logs с именем пакета;
- `config_value(user_data, key)`: строка текущего app-local config или `NULL`. Значение нельзя изменять или освобождать. Чтобы применить новые параметры, приложение вызывает `stop`, затем снова `start`.

Указатель на `host` действителен только во время `start`. Если нужны callback-вызовы после возврата, скопируйте структуру по значению (или сохраните указатели функций и `user_data`). Указатели функций и `user_data` действительны до возврата из `stop`; строки из `config_value` тоже. Плагин обязан остановить свои потоки, таймеры и observers до возврата из `stop`.

ABI 1 не вызывает `dlclose` и не освобождает загруженный образ/контекст callback-вызовов до завершения процесса. Поэтому обновление уже загруженной в этом процессе библиотеки требует перезапуска Sileo-lite; при попытке запустить изменённый образ host вернёт понятную ошибку, а не старый код.

## Проверка и лимиты

- Только thin 64-bit little-endian Mach-O, CPU arm64/arm64e, file type `MH_DYLIB`, с `LC_ID_DYLIB`.
- Размер библиотеки — до 32 MiB. Fat/universal, `.a`, `.so`, helper-исполняемые файлы и лишние `.dylib` отклоняются.
- `LC_CODE_SIGNATURE` проверяется только на наличие. Sileo-lite **не проверяет доверие подписи и не обходит code signing**. `dlopen` выполнит iOS; без подходящей подписи/политики загрузки загрузка завершится ошибкой, которая попадёт в Logs.
- Manifest и `files` проверяются до установки; сама mach-o структура проверяется ещё раз перед `dlopen`.
- Security report для native plugin всегда содержит high-finding `native.unreviewed`; пакет получает Suspicious и требует обычного подтверждения/override. Это не антивирус.

## Включение и безопасность

Плагин не запускается при установке или обновлении. Переключатель находится в карточке пакета и в **Sileo-lite Options**. Для native plugin не нужны Kernel R/W и RemoteCall; для JavaScript-твиков они по-прежнему нужны. **All On** запускает native plugin без Runtime, но при наличии JavaScript-твиков всё равно требует его.

Включение записывается в failure journal. Обычный следующий запуск восстанавливает включённый native plugin; после аварийного завершения Safe Mode отключит твики, а сбой при восстановлении снимет enabled-флаг. После установки, обновления и переустановки native plugin всегда выключен.

Плагин не песочница. Не запускайте непроверенные библиотеки на основном устройстве; закрытый тест — только на тестовом.

## Пример

[`Examples/NativePlugin`](../Examples/NativePlugin/README.md) содержит минимальный C-плагин и Makefile для проверки контракта. Библиотека, собранная без подписи, может не загрузиться на iOS; это ожидаемая ошибка code signing, а не обход политики.

## Задел на будущее

Descriptor уже содержит явный `mode` и reserved-поля, а ABI не привязан к `dlopen` в конкретном процессе. Будущий внедрённый загрузчик для SpringBoard/SPTM может реализовать тот же C-контракт в другом процессе и принимать новый `mode`; текущий host такой режим отклоняет. До появления такого загрузчика native plugin ABI 1 остаётся in-process и не является поддержкой Cydia/MobileSubstrate-твиков.

## Минимальная проверка перед публикацией

1. Собрать thin arm64 dylib из примера и проверить обычным `clang -dynamiclib`.
2. Собрать schema 2 `.deb` с корректными `files` SHA-256.
3. Установить как локальный импорт, убедиться, что пакет выключен и отчёт показывает `native-plugin`, `entrypoint`, `executables` и `native.unreviewed`.
4. Включить на тестовом устройстве, проверить запись в Logs, выключить, снова включить.
5. Проверить background/foreground, перезапуск приложения и отсутствие новых panic-логов. Это ручная проверка; автоматический запуск тестов на устройстве с активным Runtime запрещён.