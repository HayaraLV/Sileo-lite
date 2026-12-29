# Sileo-lite beta0.0.1 — экспериментальная сборка

> **НЕ ПРИГОДНА К ИСПОЛЬЗОВАНИЮ.** Это ранняя beta для разработки и тестирования. Приложенный IPA не подписан и не устанавливается обычным способом на заблокированный iPhone. Kernel R/W, RemoteCall и JS-твики могут перезапустить SpringBoard, вызвать kernel panic или потерю данных. Не устанавливайте на основное устройство.

## Что добавлено

- Нижняя вкладка **Runtime** вместо неиспользуемой News: установленные JS-твики с переключателями, настройка через Options, удаление/установка через существующий UI Sileo.
- Единый запуск **Kernel R/W + RemoteCall** с подтверждением и живым прогрессом: процент и статус `ds_run`, спиннеры и реальные состояния обоих мостов. Если включить твик при остановленном рантайме, приложение предложит поднять его и затем сразу запустит твик.
- Демо-пакеты `.deb` 1.1.1, встроенные в приложение: **Demo: Open Settings** и **Demo: Open Safari**. Они исполняются как JavaScript и вызывают SpringBoard `UIApplication.openURL:options:completionHandler:` через RemoteCall; URL меняется в конфигурации.
- Локальный импорт `.deb` из Files/Documents/AirDrop/Share с SHA-256, manifest, статическим анализом, mock-песочницей и транзакцией с backup/rollback.
- Локальные благодарности с HayaraLV и использованными проектами; экран больше не запрашивает `sileo-team.json`.

## Что реально проверено

- Debug-сборка подписана, установлена и запущена на iPhone 14 Pro (iOS 27.2.1).
- **36 обычных тестов** прошли на устройстве; **2 opt-in live-теста** пропускаются без `TEST_RUNNER_SILEO_LIVE_TWEAK_DEMO=1`.
- Локальные импорты LumenCore и AuroraAccent завершились `Transaction committed`.
- Live-проверка подтвердила реальные `ds_run()`/libkrw (`selftest rc=0`) и RemoteCall-сессию SpringBoard; JavaScript-скрипт действительно исполнялся в SpringBoard.
- Первая версия демо использовала `LSApplicationWorkspace`, затем `SBUIController`; live-лог и probe показали, что оба класса недоступны в SpringBoard на iOS 27. Финальный live-тест при незаблокированном экране выполнил `UIApplication.openURL:options:completionHandler:` и реально запустил `MobileSafari.app/MobileSafari`. Демо 1.1.1 используют этот подтверждённый путь.
- Визуальный просмотр экрана через iPhone Mirroring невозможен на этом Hackintosh; интерактивная вёрстка проверялась по логам, сборкой и тестами.

## Известные ограничения

- **Unsigned IPA** — релизный артефакт не подписан. Для запуска потребуется ваша собственная подпись/переподпись; обычная установка невозможна. Это причина пометки «пока не может использоваться».
- **SpringBoard alert.** Live-проверка показала, что создание `UIAlertController` из SpringBoard через текущий JS-мост нестабильно и перезапускает SpringBoard. Это демо удалено. Встроенные демо используют более безопасное открытие приложений.
- **App-Prefs URL.** Deep link `App-Prefs:` для Settings может измениться между сборками iOS; URL настраивается. Демо Safari использует обычный HTTPS URL.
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

SHA-256 IPA: `8daa247a89cde7ce685af862fd088b067b2a34707bc47487c65788418d295d74`
