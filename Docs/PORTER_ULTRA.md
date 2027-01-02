# Sileo_deb_Porter_Ultra

Локальный инструмент в корне проекта (`Sileo_deb_Porter_Ultra.py`). Он принимает **одну ссылку репозитория**, загружает индекс, сортирует твики по «весу» (Control Center, MilkyWay, плавающие окна, Dynamic Island, Dock, фон и т. д.), извлекает JavaScript и собирает обычные `.deb` для Sileo-lite.

Он не выполняет код из репозитория и не подменяет отсутствующие native API заглушками. JavaScript-твик получает реальный manifest, config из upstream `prefs` и упаковывается через `Tools/build_sileolite_deb.py`. Нативный `.deb` с `.dylib`/MobileSubstrate-полезной нагрузкой только анализируется и получает статус `native_port_required`: для него нужен настоящий мост API в Sileo-lite, а не фиктивный `.deb`.

## Быстрый запуск

```sh
python3 Sileo_deb_Porter_Ultra.py https://example.com/repo.json
python3 Sileo_deb_Porter_Ultra.py https://example.com/repo.json --limit 12
python3 Sileo_deb_Porter_Ultra.py https://example.com/repo.json --select com.example.tweak
python3 Sileo_deb_Porter_Ultra.py https://example.com/repo.json --list --limit 30
python3 Sileo_deb_Porter_Ultra.py https://example.com/repo.json --no-build --dry-run
```

Поддерживаются JSON-индексы Jinsb/Cyanide, Sileo JSON, Debian `Packages`/`Packages.gz` и каталоги, где нужно найти `repo.json`, `stable.json`, `stable-en.json` или `Packages`. Ссылку можно давать на индекс или на корень репозитория.

Если `raw.githubusercontent.com` возвращает 404, скрипт автоматически пробует тот же файл через jsDelivr. Если пакетные файлы в зеркале устарели и вернули 404, порт помечается `port-error`; это не считается успешным портом.

Результат по умолчанию — в `Build/SileoDebPorterUltra/`:

- `sources/<id>/SileoLite/{manifest.json,main.js}` — исходник порта;
- `debs/*.deb` — собранные пакеты для **Import Local .deb…**;
- `porter-report.json` — ссылки, SHA-256 индекса, статусы, использованные hook-функции и пути к сборкам.

## Флаги

- `--limit N` — сколько самых тяжёлых пакетов обработать (по умолчанию 8).
- `--select ID` — конкретный пакет; можно повторять или перечислить через запятую.
- `--list` — показать рейтинг и совпадения ключевых слов без загрузки полезной нагрузки.
- `--no-build` — записать исходники без упаковки.
- `--dry-run` — только загрузить и показать рейтинг.
- `--out DIR` — другой каталог результата.

## Что уже встречается в присланных репозиториях

Помимо уже портированных DuoBar, DockMotion, AniTime, Gravity Lite, IslandPets, LineageQS и CCHUD, в индексах встречаются тяжёлые JS-твики: **Control Center iOS 18**, **MilkyWay Pro**, **MilkyWay Plus** (несколько изданий), **Qennnt Windows**, **Meizu Freeform**, **GlassWindow**, **ArcWin**, **Dynamic Island Liquid Glass**, **Gravity Lite** и **Control Center iOS 15/16**.

Они ещё не включены в публичную библиотеку: сначала порт и `.deb` нужно проверить на устройстве. Скрипт делает эту цепочку воспроизводимой, но не объявляет непроверенный порт стабильным.

## Совместимость и ограничения

- Hook-движок Jinsb/Cyanide в Sileo-lite ограничен; `hook(`/`always(` в отчёте — сигнал проверить зависимости до установки.
- Native-твики, которые патчат SpringBoard-классы через MobileSubstrate/Cyanide `.dylib`, требуют отдельного нативного порта. Скрипт покажет их состав и не станет выдавать за готовый пакет.
- Проверка SHA-256 выполняется, если индекс её публикует. Для сторонних ссылок доверие остаётся на усмотрение пользователя.
- Это внешний Python-инструмент. Он доступен локально и не требует встраивания в бинарник; отдельного ограничения «только Ultimate Pro/Tester» в нём нет. Если нужен запрет для остальных планов, его нужно реализовать в приложении, а не в скрипте.
