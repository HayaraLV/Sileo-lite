# Sileo-lite: состояние и roadmap

Обновлено: 2026-12-29. Это рабочий план, а не обещание сроков. Всё, что помечено «проверено», подтверждено сборкой/тестами/логом на физическом iPhone 14 Pro (iOS 27.2.1), если не указано иное.

## Уже сделано

### Стабильность

- [x] Упорядоченный lifecycle для `ds_run` / RemoteCall: `on_cleanup` → RemoteCall destroy → `ds_fini()` перед respring и terminate.
- [x] Background: остановка persistent-твиков, `ds_suspend_carrier()`, foreground `ds_resume_carrier()`, повторный RemoteCall без повторного `ds_run()`.
- [x] Live-тест background/foreground цикла: carrier resume `rc=0`, RemoteCall пересоздан, teardown завершён, новых panic-логов нет.
- [x] Live-тест Gravity: 9 иконок SpringBoard, physics behaviors, штатный `on_cleanup` → `sileo_gravity_stop`.
- [x] Destructive live respring: teardown до payload, SpringBoard PID 37→625, завершение приложения после respring; новых `panic-full` нет (57 файлов до и после).
- [x] Реальный background через Safari + SIGKILL фонового процесса (DEBUG env): carrier приостановлен, SpringBoard жив, новых `panic-full` нет.
- [x] Stacked remote teardown защищён generation guards и serial cleanup queue; pending teardown при активном `ds_run`.

### Твики и UI

- [x] Manifest `activation`: `persistent` (switch) и `action` (кнопка Run, engine освобождается сразу).
- [x] `on_cleanup(function)` — общий контракт восстановления для будущих цветовых/визуальных твиков.
- [x] Generic native bridge Gravity: `sileo_gravity_apply/update/explode/stop`; параметры magnitude, bounce, friction, resistance, angular resistance, include dock, rotation.
- [x] Runtime: three sections only; dev tools перенесены в Settings; контраст detail-текста исправлен на полный `.sileoLabel`.
- [x] Карточка установленного пакета: кнопка **Change** для любого непустого `config`.
- [x] `color` редактируется системным `UIColorWell`; sliders, toggles, pickers уже были и остаются.
- [x] Демо 1.2.0 Open Settings/Open Safari переведены на one-shot actions; добавлен Gravity 1.0.0.

### Библиотека

- [x] GitHub Pages: [hayaralv.github.io/Sileo-lite/](https://hayaralv.github.io/Sileo-lite/).
- [x] `site/library.json` со всеми безопасными тестовыми пакетами; `site/welcome.json` для приветствия.
- [x] Debian-репозиторий `site/repo/` с `Packages` и `debs/*.deb`; его можно добавить как источник Sileo-lite.
- [x] Генератор [`Tools/build_library_site.py`](../Tools/build_library_site.py) проверяет id/version и SHA-256, копирует пакеты и пересобирает индексы.
- [x] Welcome-экран в приложении: получает greeting и список пакетов с сайта при холодном запуске, показывает offline fallback, не устанавливает пакеты и не запускает kernel.

### Документация

- [x] [`Docs/TWEAK_AUTHORING.md`](TWEAK_AUTHORING.md): manifest, activation, config, JS bridge, cleanup, Gravity, сборка `.deb`, публикация в библиотеку.
- [x] [`Docs/TESTING.md`](TESTING.md): матрица, live-тесты, ограничения.
- [x] README и release notes обновляются вместе с артефактом.

## Следующие шаги

### 1. In-app JS → `.deb` builder (отложено по решению пользователя)

Статус: **roadmap / не начато**. Сейчас твик создаётся вручную: `main.js`, `manifest.json`, затем `Tools/build_sileolite_deb.py`. В приложении сборщика пока нет.

Когда дойдёт очередь:

- редактор `manifest.json` (id, name, version, author, activation, minIOS, permissions, config);
- редактор JavaScript с проверкой Esprima и тем же `SecurityAnalyzer`/mock sandbox, что и для импорта;
- предварительный просмотр сгенерированного `control` и списка файлов;
- сборка ar + plain tar (gzip/bzip2 по желанию) полностью на устройстве;
- запись `.deb` в Documents и экспорт через share sheet / AirDrop;
- тесты: roundtrip «собрать → импортировать своим же `PackageManager` → сверить SHA/manifest», path traversal, лимиты, запрет native runtime;
- никаких maintainer scripts, подписи или native-инъекций даже в будущем.

Почему отложено: сначала нужны надёжная модель твиков, реальный визуальный пример (Gravity) и публичная библиотека. Сборщик должен переиспользовать уже проверенные manifest/verifier/sandbox, а не создавать второй несовместимый формат.

### 2. Больше визуальных твиков

Кандидаты после Gravity:

- accent/color tweaks для SpringBoard (например, подсветка иконок или dock) с `on_cleanup`;
- скрытие/изменение подписей и размеров иконок;
- blur/alpha/depth эффекты;
- новые параметры Gravity (shake через accelerometer) после проверки стабильности.

Критерий готовности каждого: `.deb` с manifest, `activation` и config; `on_cleanup` возвращает исходное состояние; обычные unit-тесты; opt-in live-тест на iPhone; запись в `site/library.json`; отсутствие новых panic в `systemCrashLogs`.

### 3. Lifecycle и стабильность

- [x] Подтверждённый respring → завершение приложения → проверка отсутствия panic: выполнено destructive live-тестом; сам WebKit respring payload остаётся best-effort и требует ручного повтора через UI.
- [ ] Прогон нескольких background/foreground циклов подряд с Gravity и one-shot действием.
- [ ] Автоматическая проверка `systemCrashLogs` после тестового прогона.
- [ ] Явная диагностика незавершённого teardown в UI при следующем запуске.

### 4. Библиотека и формат источников

- [ ] Подписанный JSON-индекс `.sig` для библиотеки (Ed25519 public key в приложении/инструкции).
- [ ] Автоматическая публикация `site/` в `gh-pages` из CI после изменения `library.json`.
- [ ] Скриншоты/демо-ролики визуальных твиков (без выдачи их за подтверждённое поведение до live-теста).
- [ ] Версии/архив старых `.deb` и changelog в карточке сайта.
- [ ] Проверка exact SHA-256 скачанного `.deb` на сайте (уже есть в `library.json`/`Packages`; добавить ручную кнопку verify).

### 5. Инфраструктура и безопасность

- [ ] Изоляция JS-исполнения на уровне процесса/памяти (сейчас JSContext + кооперативные лимиты).
- [ ] Ограничение одновременных persistent JS engine и общий lock/очередь для C-моста Gravity.
- [ ] Подпись IPA/распространение для обычных пользователей; пока beta-ассет unsigned и помечен «не пригодна к использованию».
- [ ] CI-сборка и автоматические тесты на подключённом устройстве там, где это возможно.

## Явно вне scope сейчас

- Native dylib/SpringBoard extensions и MobileSubstrate.
- Maintainer scripts (`preinst`/`postinst`/`prerm`/`postrm`).
- Автоматический respring/reboot или автоматический kernel exploit при запуске.
- Гарантия безопасности сторонних твиков: статический анализ и mock sandbox — оценка риска, не антивирус.
