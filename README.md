# Sileo-lite

Публичный репозиторий **документации и инструкций** Sileo-lite для iOS 27.0–27.2.1.

Исходный код приложения, Xcode-проект, тесты, внутренние сборки, IPA, серверные ключи и закрытые бэкапы в этом репозитории не публикуются. Текущая сборка **2.0.0 RRC (build 48)** распространяется только на устройство владельца, здесь не выкладывается.

## RRC (build 48)

- `supportedBuilds` поддерживает диапазоны и сравнения: `>=45`, `<48`, `<=48`, `>45`, `=47`, `>=45,<48`; записи массива объединяются по OR. Библиотека из 56 пакетов переведена на `">=45"`.
- Ultimate больше не использует публичный UUID-allowlist. Лицензии подписаны Ed25519, содержат plan/capabilities и привязаны к salted installation code; приватный ключ не входит в приложение и репозиторий.
- **Developer Studio** (Ultimate Pro): локальные проекты, структура файлов, UTF-8 редактор, проверка JSON manifest и сборка `.deb` с Share sheet.
- `JITGlassUI` 2.1.0/2.2.2 проверен на RemoteCall-мосте. Настоящего SpringBoard/SPTM-загрузчика и Jinsb assembly-runtime в RRC нет; Glass Island и часть `sbh_*` API остаются ограниченными.

- Публичная библиотека и базовый репозиторий: [hayaralv.github.io/Sileo-lite/repo/](https://hayaralv.github.io/Sileo-lite/repo/) — **56 пакетов**.
- Публичный релиз старой ветки: [v1.3.0 (build 34)](https://github.com/HayaraLV/Sileo-lite/releases/tag/v1.3.0).
- Публичные страницы: [hayaralv.github.io/Sileo-lite/](https://hayaralv.github.io/Sileo-lite/).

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

## Безопасность

В публичных файлах нет сырых UUID устройств, приватных ключей подписи, платёжных секретов или действующих license-токенов. Ultimate-лицензии проверяются подписью Ed25519 и привязаны к установке; публичный ключ проверки не позволяет выпускать лицензии. Исходники и signing key хранятся отдельно.

Не устанавливайте неподписанные IPA из старых релизов на основное устройство. Kernel R/W может привести к panic/перезагрузке; используйте тестовое устройство и резервную копию.
