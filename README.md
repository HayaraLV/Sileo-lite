# Sileo-lite

Публичный репозиторий **документации и инструкций** Sileo-lite для iOS 27.0–27.2.1.

Исходный код приложения, Xcode-проект, тесты, внутренние сборки, IPA, серверные ключи и закрытые бэкапы в этом репозитории не публикуются. Текущая ветка **2.0.0 RRC** распространяется только как device-only сборка и здесь не выкладывается.

- Публичная библиотека и базовый репозиторий: [hayaralv.github.io/Sileo-lite/repo/](https://hayaralv.github.io/Sileo-lite/repo/) — **56 пакетов**.
- Публичный релиз старой ветки: [v1.3.0 (build 34)](https://github.com/HayaraLV/Sileo-lite/releases/tag/v1.3.0).
- Публичные страницы: [hayaralv.github.io/Sileo-lite/](https://hayaralv.github.io/Sileo-lite/).

## Документация

- [Руководство разработчика твиков](Docs/TWEAK_AUTHORING.md)
- [Фоновые интерактивные оверлеи](Docs/BACKGROUND_OVERLAYS.md)
- [Ultimate и лицензирование](Docs/ULTIMATE_ACCESS.md)
- [Портированные Jinsb/Cyanide-твики](Docs/PORTED_TWEAKS.md)
- [Архитектура и границы](Docs/ARCHITECTURE.md)
- [Проверка и безопасный live-процесс](Docs/TESTING.md)
- [MilkyWay](Docs/MILKYWAY.md)
- [Native plugins ABI 1](Docs/NATIVE_PLUGINS.md)
- [Ultimate Access](Docs/ULTIMATE_ACCESS.md)
- [Дорожная карта](Docs/ROADMAP.md)
- [Изменения](CHANGELOG.md)
- [Авторы и лицензии](Docs/CREDITS.md)

## Безопасность

В публичных файлах нет сырых UUID устройств, приватных ключей подписи, платёжных секретов или действующих license-токенов. Ultimate-лицензии проверяются подписью Ed25519 и привязаны к установке; публичный ключ проверки не позволяет выпускать лицензии. Исходники и signing key хранятся отдельно.

Не устанавливайте неподписанные IPA из старых релизов на основное устройство. Kernel R/W может привести к panic/перезагрузке; используйте тестовое устройство и резервную копию.
