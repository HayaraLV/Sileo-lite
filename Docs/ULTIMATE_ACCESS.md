# Ultimate и лицензирование

Статус: **Sileo-lite v2.0.0 (build 54)**. Публичный UUID-allowlist удалён; IPA 2.0.0 пока не приложена.

## Build 54 — серверные ключи активации (SLA1)

**Для пользователя:** Settings → About → Ultimate Access → **Activate License or Key…** → вставить ключ вида `SLA1-…`. Приложение само передаёт на сервер installation hash и получает подписанный `SLU1`-токен для этого устройства. **Не нужно присылать владельцу UDID, installation code или другие цифры.** Ключ нигде не отображается и не логируется после ввода.

- **Ручные ключи вместо последовательных ID.** Сервер генерирует 160-битные случайные ключи через `secrets.token_bytes`; в БД хранится только SHA-256 хэш ключа. Полный ключ показывается один раз при создании.
- **Лимит активаций.** Владелец задаёт 1, 5, 10 или любое значение 1…10000. Лимит и количество использованных/оставшихся активаций проверяются на сервере внутри транзакции `BEGIN IMMEDIATE`; приложение только отображает полученные счётчики.
- **Привязка к устройству.** Сервер хранит HMAC от installation hash (не raw UDID и не сам installation code). Повторная активация того же устройства с тем же ключом не расходует новый слот. После переустановки приложения тот же hardware-bound installation hash находит существующую активацию; для этого достаточно снова ввести ключ. Отозванная активация этого устройства не пересоздаётся.
- **Подпись и проверка.** Сервер подписывает токен тем же Ed25519-ключом, чей публичный ключ закреплён в приложении. Приложение проверяет подпись, срок и `device == currentHash`; сервер никогда не отдаёт signing key, admin token или device pepper в IPA/репозиторий.
- **Обновление и отзыв.** Токен — lease на 30 дней по умолчанию. При каждом запуске/возврате в foreground приложение вызывает `/v1/refresh` с activation secret из Keychain; сервер проверяет статус ключа, активации, device reference и подпись. `revoke`/`block` ключа или отдельной активации удаляет текущую лицензию при следующей онлайн-проверке. Без сети действует уже выданный lease до истечения; это осознанный offline-компромисс.
- **История и блокировка.** Сервер ведёт события `key_created`, `activated`, `reactivated`, `refreshed`, `activation_failed`, `key_blocked`, `key_revoked`, `activation_revoked` и IP; временный rate-limit защищает от перебора. Владелец может `block`/`unblock`/`revoke` ключ и отдельную активацию, менять лимит с учётом уже использованных слотов.
- **Простая выдача владельцу.** `Tools/license_admin.py create --plan ultimate --limit 5` (или веб-панель `/admin` на сервере) создаёт ключ, показывает его один раз и выводит `used/limit/remaining`. `list`, `show`, `block`, `unblock`, `revoke`, `activation-revoke` управляют активациями и историей. Админ-токен и signing key находятся только на сервере/в CLI.
- **Совместимость.** Старые офлайн `SLU1`-токены, owner bootstrap, локальный owner-only License Issuer, Tester/Owner/Pro, Revert/Remove и формат payload не менялись. Серверные токены — тот же формат `SLU1`, поэтому старый verifier работает без изменений. Старые лицензии не требуют перевыпуска. Планы SLA1: `tester`, `dev`, `ultimate`, `ultimate-pro`/`pro`; capabilities — как у существующих планов.
- **Конфигурация сервера.** Публичный URL задаётся через build setting `LICENSE_ACTIVATION_URL`, Info.plist `LicenseActivationURL` или HTTPS-файл `site/license-server.json` (`{"base_url":"https://…"}`); для локальной проверки допустим env `SILEO_LICENSE_SERVER_URL` (только localhost/частные IP/.local по HTTP). Публичный сервер должен работать за HTTPS. Серверный код и deploy-инструкция — в приватном `Server/README.md`; секреты (`LICENSE_SIGNING_KEY_BASE64`, `LICENSE_ADMIN_TOKEN`, `LICENSE_DEVICE_PEPPER`) в публичный GitHub и IPA не входят. Публичный build без настроенного URL показывает понятное сообщение «Online activation is not configured», а не фиктивную активацию.

## Build 52 — License Issuer в Settings

Пункт **License Issuer** перенесён из Developer Studio в самый низ Settings — в секцию About, сразу после Ultimate Access. Строка добавляется только при активной owner-лицензии; для остальных пользователей её нет. Дополнительный owner-guard остаётся в `LicenseIssuer.issue` и при импорте ключа. Криптография, планы, форматы токенов, Keychain-хранение ключа и офлайн-выпуск не менялись. Все остальные операции с лицензиями (Ultimate Access, импорт, Revert, Remove) остаются в Settings → About → Ultimate Access.

## Build 51 — планы, revert и owner-only эмитент

- **Планы:** `Tester`, `DEV`, `Ultimate`, `Ultimate Pro`, `User (No License)`. Старые подписи `owner` и `pro` сохранены: существующие owner/pro-лицензии не требуют перевыпуска. `owner` остаётся `Ultimate Owner`, `pro` — `Ultimate Pro`. План `user` не даёт capabilities. Поле статуса различает отсутствующую и неактивную лицензию.
- **Управление:** перед импортом новой лицензии предыдущая валидная сохраняется отдельно. В Ultimate Access доступны **Revert Previous License** и **Remove Imported License** только после destructive-подтверждения; Revert восстанавливает предыдущий подписанный и привязанный к этой установке токен. Токен не показывается в логах и не печатается в UI.
- **Проверка:** подпись/срок/device binding перепроверяются при запуске и возврате приложения в foreground (`refreshIfNeeded`), а также по кнопке Refresh. Отозванные capabilities исчезают после перепроверки integrity guard.
- **Owner-only License Issuer:** в Dev Studio → список проектов → **Issue License** (в build 51; с build 52 перенесён в Settings → About). Доступен только при активном плане `owner`. Владелец импортирует base64 32-байтный Ed25519 private key; приложение проверяет, что он соответствует закреплённому публичному ключу, и хранит ключ в Keychain (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`). Экран выпускает device-bound токен для выбранного installation code, ID, срока (0 = бессрочно, до 3650 дней) и плана. Токен копируется в clipboard и доступен через Share; в лог пишутся только план, ID и срок. Удаление ключа из Keychain не отзывает уже выданные лицензии.
- **Presets capabilities при выпуске:** Tester и Ultimate Pro — все четыре; DEV — `build-override` и `developer-studio`; Ultimate — `build-override`, `developer-studio`, `premium-library`; User (No License) — пусто. Это offline-лицензии; серверной подписки, оплаты, автоматического продления и онлайн-отзыва нет. CLI `Tools/issue_ultimate_license.swift` остаётся альтернативой на Mac, а приватный ключ по-прежнему должен находиться только у владельца.

## Что изменилось

Старая схема публиковала SHA-256 токены в `site/ultimate-access.json` и показывала UUID/токен в UI. В RRC её больше нет:

- нет публичного allowlist и сетевого запроса прав;
- нет показа сырого UUID или license-токена в интерфейсе;
- лицензия — подписанный **Ed25519** токен, привязанный к установке;
- приложение хранит только публичный ключ проверки; приватный signing key в исходники, IPA и публичный GitHub не попадает;
- capabilities перечисляются в подписанном payload, поэтому новые функции можно добавлять без перевыпуска старых лицензий.

Это не гарантирует невозможность взлома клиента: модифицированную сборку можно патчить, а владелец устройства может извлечь свои данные. Практическая защита: исходники закрыты, токены не публикуются, лицензия подписана и не работает на другой установке, а чувствительные операции в будущем нужно выносить на сервер. Абсолютную защиту от пиратства client-only приложение обеспечить не может.

## AppIntegrityGuard (build 49)

Перед запуском UI и RemoteCall приложение вызывает C-хелпер `ch_deny_debugger()`, который через `dlsym` находит `ptrace` и выполняет `PT_DENY_ATTACH`. Дополнительно `AppIntegrityGuard` проверяет:

- трассировку текущего процесса через `sysctl` (`P_TRACED`);
- наличие `DYLD_INSERT_LIBRARIES`, XCTest-окружения и загруженных образов с именами frida/cycript/substrate/libhooker/ellekit/libjailbreak;
- известные пути инструментации (frida-server, Frida.app, libsubstrate/libhooker/libellekit);
- DEBUG-хук `SILEO_SIMULATE_TAMPER=1` для проверки отзыва без реального взлома.

Если проверка не пройдена, `UltimateAccess.capabilities` возвращает пустой список: платные функции (включая Developer Studio и его вкладку Develop) отключаются, но бесплатное управление пакетами продолжает работать. Приватный owner-override для локальной отладки — `SILEO_ALLOW_DEBUGGER=1`; он не присутствует в обычном запуске. Live build 49: чистый запуск — `compromised=false` и все 4 capability; `SILEO_SIMULATE_TAMPER=1` — `compromised=true`, capabilities пусты, вкладка Develop скрыта при включённом Developer Mode.

Граница честно ограничена: `PT_DENY_ATTACH` и проверки образов повышают стоимость отладки/инструментации, но не являются криптографическим барьером. Kernel-level атакующий может патчить или дампить собственный процесс; для критичных операций нужен серверный gate. Защита не заявляется как невозможность decrypt/dump.

## Capabilities

| Capability | Что даёт | Статус |
|---|---|---|
| `build-override` | Установка/запуск пакетов вне `supportedBuilds` с предупреждением | реализовано |
| `developer-studio` | Локальные проекты, просмотр структуры, редактор и сборка `.deb` | реализовано |
| `advanced-injection` | Будущий нативный SpringBoard/SPTM-загрузчик | зарезервировано |
| `premium-library` | Доступ к будущим закрытым пакетам/каналам | зарезервировано |

`advanced-injection` и `premium-library` в RRC пока не открывают несуществующий функционал. Они появятся в подписанных лицензиях заранее, чтобы потом не менять формат.

## Формат лицензии

Токен:

```
SLU1.<base64url(JSON payload)>.<base64url(Ed25519 signature)>
```

Подписывается строка `SLU1.<payload>`. Payload:

```json
{
  "v": 1,
  "id": "PRO-2027-0001",
  "plan": "pro",
  "features": ["build-override", "developer-studio"],
  "device": "<installation code>",
  "issuedAt": 1798797000,
  "expiresAt": null
}
```

`device` — 64-символьный installation code, а не UUID. Он вычисляется из системного идентификатора с солью и показывается только по явной кнопке **Copy Installation Code**. Кнопки показа/копирования UUID и license-токена удалены. `expiresAt` — Unix seconds; `null`/отсутствие означает бессрочную лицензию.

## Как выдать лицензию

Приватный ключ хранится **вне репозитория**. Например, на Mac владельца: `~/Desktop/Sileo-lite-Ultimate/signing-key.txt` (права 600). Сделайте защищённую резервную копию ключа: без него новые лицензии выпустить нельзя.

Покупатель присылает installation code из **Settings → About → Ultimate Access → Copy Installation Code**. Владелец подписывает лицензию:

```sh
swift Tools/issue_ultimate_license.swift \
  --key /path/outside/repo/signing-key.txt \
  --device <installation-code> \
  --id PRO-2027-0001 \
  --plan pro \
  --expires 1830334800 \
  --features build-override,developer-studio
```

Без `--expires` лицензия бессрочная. Без `--features` выдаются все четыре capability. Готовый токен передаётся покупателю. Покупатель открывает **About → Ultimate Access → Import License…**, вставляет токен и нажимает **Import**.

Проверка полностью офлайн: сервер для базовой продажи не нужен, ежемесячных расходов на инфраструктуру нет. Платёжный провайдер/бот добавляется отдельно; он должен выдавать подписанный токен только после оплаты. Не храните приватный ключ на сервере оплаты в открытом виде и не встраивайте его в приложение.

## Owner-лицензия

В сборку встроена owner-лицензия с планом `owner` и всеми capability, привязанная к текущему installation code владельца. Она не даёт доступа на других устройствах. Если меняется установка/устройство, owner-лицензию нужно выпустить заново тем же ключом.

## Отзыв и подписки

Офлайн-токен нельзя отозвать без сетевой проверки. Если понадобятся подписки/отзыв, добавьте серверный список отозванных `id` с подписью и коротким TTL. Не заменяйте подпись на публичный JSON с «токенами» устройств. Высокорисковые функции (например, будущая инъекция) лучше выдавать после серверного подтверждения, а не только по локальному флагу.

## UI

**Settings → About → Ultimate Access** показывает план, ID лицензии, срок, capabilities и кнопки:

- **Copy Installation Code** — salted digest, не UUID и не license token;
- **Import License…** — вставка `SLU1…`;
- **Remove Imported License** — удалить импортированную лицензию (owner bootstrap остаётся, если он действует);
- **Refresh** — перечитать и перепроверить локальную подпись/срок.

Лицензия и сырой UUID не пишутся в Logs. В лог попадает только факт проверки и план/capabilities.

## Проверка

`UltimateAccessTests` проверяет:

- стабильность salted installation code и отсутствие raw UUID в результате;
- валидную Ed25519-лицензию и набор capabilities;
- привязку к installation code;
- отказ при истечении срока и повреждённой подписи;
- валидность встроенной owner-лицензии.

**Build 48 live:** `Ultimate license checked` показал `Ultimate Owner` и все четыре capability; DEBUG-хук Developer Studio собрал `.deb`. **Build 49 live:** установлен подписанный Debug после фонового teardown; `Ultimate Owner` и capabilities подтверждены, `compromised=false`; вкладка Develop появилась при `-DeveloperMode YES` и скрылась при `SILEO_SIMULATE_TAMPER=1`; `build-override`-пакет в этом прогоне не устанавливался. **Build 50:** строка Ultimate обновляется по `UltimateAccess.changedNotification` и при открытии диалога; импорт лицензии именно тестера на устройстве владельца не проверялся (device-bound).

## Экономика

- Подпись Ed25519 и офлайн-проверка: **0 ₽** инфраструктуры.
- Ручная выдача лицензий: **0 ₽**, пока продажи небольшие.
- Платёжный провайдер: только комиссия за транзакцию; для первых продаж можно вручную подтверждать оплату и выдавать токен.
- Сервер нужен только для подписок/отзыва/автоматизации — его можно добавить позже без изменения формата лицензий.
