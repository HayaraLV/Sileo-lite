# Sileo-lite beta0.0.1 — экспериментальная сборка

> **НЕ ПРИГОДНА К ИСПОЛЬЗОВАНИЮ.** Это ранняя beta для разработки и тестирования. Приложенный IPA не подписан и не устанавливается обычным способом на заблокированный iPhone. Kernel R/W, RemoteCall и JS-твики могут перезапустить SpringBoard, вызвать kernel panic или потерю данных. Не устанавливайте на основное устройство.

## Что добавлено

- Нижняя вкладка **Runtime** вместо неиспользуемой News: установленные JS-твики с переключателями, настройка через Options, удаление/установка через существующий UI Sileo.
- Единый запуск **Kernel R/W + RemoteCall** с подтверждением и живым прогрессом: процент и статус `ds_run`, спиннеры и реальные состояния обоих мостов. Если включить твик при остановленном рантайме, приложение предложит поднять его и затем сразу запустит твик.
- Демо-пакеты `.deb`, встроенные в приложение: **Demo: Open Settings** и **Demo: Open Safari**. Они исполняются как JavaScript в SpringBoard через RemoteCall и открывают приложение; bundle ID меняется в конфигурации.
- Локальный импорт `.deb` из Files/Documents/AirDrop/Share с SHA-256, manifest, статическим анализом, mock-песочницей и транзакцией с backup/rollback.
- Локальные благодарности с HayaraLV и использованными проектами; экран больше не запрашивает `sileo-team.json`.

## Что реально проверено

- Debug-сборка подписана, установлена и запущена на iPhone 14 Pro (iOS 27.2.1).
- **36 обычных тестов** прошли на устройстве; **1 opt-in live-тест** пропускается без `TEST_RUNNER_SILEO_LIVE_TWEAK_DEMO=1`.
- Локальные импорты LumenCore и AuroraAccent завершились `Transaction committed`.
- Live-проверка подтвердила реальные `ds_run()`/libkrw (`selftest rc=0`) и RemoteCall-сессию SpringBoard; JavaScript-скрипт действительно исполнялся в SpringBoard.
- Первая версия демо использовала `LSApplicationWorkspace`; live-лог показал, что этот класс недоступен в SpringBoard. Демо переведены на `SBApplicationController` + `SBUIController.activateApplication:`. Повторный live-прогон после замены не завершён из-за нестабильности устройства, поэтому демо открытия приложений считаются экспериментальными.
- Визуальный просмотр экрана через iPhone Mirroring невозможен на этом Hackintosh; интерактивная вёрстка проверялась по логам, сборкой и тестами.

## Известные ограничения

- **Unsigned IPA** — релизный артефакт не подписан. Для запуска потребуется ваша собственная подпись/переподпись; обычная установка невозможна. Это причина пометки «пока не может использоваться».
- **SpringBoard alert.** Live-проверка показала, что создание `UIAlertController` из SpringBoard через текущий JS-мост нестабильно и перезапускает SpringBoard. Это демо удалено. Встроенные демо используют более безопасное открытие приложений.
- Поддерживаются только Sileo-lite-совместимые `.deb` с `SileoLite/manifest.json`: JS, resource и configuration. MobileSubstrate dylib, native libraries и SpringBoard extensions не поддерживаются.
- XZ/zstd не поддерживаются. Maintainer scripts не выполняются.
- Kernel R/W и RemoteCall не запускаются автоматически; для реального использования нужен подходящий подписанный профиль и ваше подтверждение.

## Проверочная сборка

```sh
xcodebuild -project Sileo-lite.xcodeproj -scheme Sileo-lite -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath /tmp/SileoLiteReleaseDerived \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
```

Артефакт релиза: `Sileo-lite-beta0.0.1-unsigned.ipa`.

SHA-256 IPA: `cc79cd5c3896cc8c32964930aeb779c8c8804e363a2c288cbb83e91b367a097f`
