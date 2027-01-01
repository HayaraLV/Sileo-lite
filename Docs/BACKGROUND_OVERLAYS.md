# Интерактивные JS-оверлеи в фоне

Статус: **2.0.0 RRC (build 49); режим введён в build 47**. Проверен на физическом iPhone 14 Pro (iOS 27.2.1). Это не SpringBoard-инъекция и не универсальный фоновый демон: удержание работает, пока жив процесс Sileo-lite.

## Зачем нужен `background: "hold"`

Обычный persistent JS-твик выполняется в процессе Sileo-lite. Для `background: restore` приложение при уходе в фон останавливает движок, уничтожает RemoteCall и приостанавливает carrier. Для `background: persist` native-эффект остаётся в SpringBoard, но JS-таймеры и опрос через RemoteCall останавливаются.

Если оверлею нужно **реагировать на палец и двигаться на Home Screen или поверх другого приложения**, его JS-цикл должен продолжать работать. Для этого manifest явно включает:

```json
{
  "runtime": "javascript",
  "activation": "persistent",
  "background": "hold"
}
```

Без `background: "hold"` скрипт остаётся foreground-only. Одного наличия `every()`/`after()` или нативного окна в SpringBoard недостаточно.

| `background` | Native-эффект в SpringBoard | JS-таймеры и RemoteCall в фоне | Когда использовать |
|---|---|---|---|
| `restore` (по умолчанию) | Снимается через `on_cleanup` | Останавливаются | Обычные изменения, не требующие фона |
| `persist` | Остаётся | Останавливаются | Анимации и визуалы, которые рисует сам SpringBoard |
| `hold` | Остаётся | **Продолжают работать** | Интерактивные оверлеи: drag, кнопки, запуск приложений |

`hold` — осознанно более дорогой режим: включается беззвучный audio keep-alive, приложение и RemoteCall остаются активны в фоне, расход батареи выше. Не ставьте его обычным визуальным эффектам.

## Контракт скрипта

При включении пакета Sileo-lite сам берёт hold. Закрывать оверлей нужно штатно:

```js
function closeOverlay() {
  removeViewsAndStopTimers();     // ваша очистка
  backgroundHold(false);          // запрос на снятие hold
}

on_cleanup(function() {
  removeViewsAndStopTimers();
  // hold снимет TweakRuntimeManager; повторный вызов не обязателен
});
```

- `backgroundHold(true)` — запросить/подтвердить hold. Возвращает `true`, если пакету разрешён `background: "hold"` и беззвучная аудиосессия работает; иначе `false`.
- `backgroundHold(false)` — запросить снятие hold. Возвращает `true`, если запрос принят. В фоне перед снятием Sileo-lite сначала безопасно отключает RemoteCall/carrier и только потом останавливает аудиосессию.
- Если `backgroundHold(false)` вызван на переднем плане, hold снимается сразу. При следующем уходе в фон движок остановится штатно.
- **Не вызывайте `false` и сразу `true` в одном тике без необходимости**: освобождение из фона выполняется асинхронно через main queue.
- Пока пакет включён, автодержание восстанавливается при запуске движка. При выключении пакета `TweakRuntimeManager` вызывает `on_cleanup` и снимает owner.

Примеры manifest и закрытия окна находятся в `DemoTweaks/Sources/Ports` (окна создаются через RemoteCall) и в [`TWEAK_AUTHORING.md`](TWEAK_AUTHORING.md).

## Что происходит по шагам

1. Пользователь включает пакет с `background: "hold"`.
2. `TweakRuntimeManager` до первого выполнения скрипта берёт именованный audio-hold `tweak:<packageID>`.
3. При уходе в фон Sileo-lite сохраняет только `.persist`-эффекты и `.hold`-пакеты с живым owner. Остальные движки останавливаются с `on_cleanup`.
4. Если активен хотя бы один `.hold`, приложение не вызывает `RemoteCall suspend`: JS-таймеры и опрос SpringBoard продолжают работать. В Logs появляется `Interactive background hold active; keeping RemoteCall/carrier alive`.
5. Снятие hold:
   - **штатное выключение пакета** — `on_cleanup`, освобождение owner; при следующем фоне carrier приостанавливается;
   - **`backgroundHold(false)` в фоне** — сначала `RemoteCall suspend`, затем освобождение аудиосессии; в Logs: `Interactive overlay released background hold; suspending RemoteCall/carrier`;
   - **потеря/отказ аудиосессии** — приложение не считает hold активным и уходит в обычный безопасный background teardown.
6. При возврате в приложение существующий RemoteCall продолжает работать. Повторный `ds_run()` не выполняется.

Hold общий для владельцев. У MilkyWay отдельный owner `milkyway`; если одновременно открыт JS-оверлей, освобождение одного владельца не отключает фон, пока держится другой. Пока пакет включён, hold автоматически возвращается после успешного перезапуска движка.

## Диагностика

В `Library/Application Support/SileoLite/logs.jsonl` и приложения Logs ищите:

- `Interactive background hold active` — owner взят, аудиосессия работает;
- `Interactive background hold unavailable` — аудио не запустилось; пакет продолжит работать только на переднем плане;
- `Interactive background hold active; keeping RemoteCall/carrier alive` — приложение в фоне удерживает Runtime;
- `Interactive overlay released background hold; suspending RemoteCall/carrier` — штатное снятие из JS;
- `RemoteCall suspended for background` — RemoteCall/carrier действительно освобождены;
- `Tweak stopped` и `hold cleanup`/ваш cleanup-лог — выключение прошло.

В `failure-state.json` во время удержания ожидаемы `state=running`, `operation=background-hold`, `runtimeActive=true`. После штатного снятия — `state=suspended`; считать `runtimeActive=true` ошибкой не нужно: журнал хранит факт наличия Runtime до приостановки.

## Live-проверка build 47

Проверено на iPhone 14 Pro (iOS 27.2.1), без публикации IPA:

- временный тестовый пакет с `background: "hold"` создал окно и двигал квадрат JS-таймером;
- после ухода в фон в логе шли `hold tick` с меняющимися координатами, а `failure-state.json` показывал `operation=background-hold`;
- возврат в приложение не пересоздал движок, таймеры продолжили идти;
- выключение пакета в UI выполнило `on_cleanup`, `Tweak stopped`, после следующего фона — `RemoteCall suspended for background`;
- отдельный тест закрыл оверлей и вызвал `backgroundHold(false)` в фоне: в логе появились `Interactive overlay released background hold; suspending RemoteCall/carrier` и `RemoteCall suspended for background`, состояние стало `suspended`.

Тестовые пакеты имели ID `com.sileolite.mvp.holdtest` и `com.sileolite.mvp.holdrelease`; в публичный репозиторий они не входят. Проверка новых `panic-full` после теста: новых файлов нет, последний — 15:05. См. [`TESTING.md`](TESTING.md).

## Ограничения

- Это **не** SpringBoard-инъекция: JS и RemoteCall остаются в процессе Sileo-lite. Если пользователь принудительно завершит Sileo-lite, оверлей перестанет двигаться и `on_cleanup` может не выполниться; на следующем запуске сработает failure guard/Safe Mode.
- Беззвучная аудиосессия может быть остановлена системой; при отказе `acquire` hold не считается активным и приложение использует обычный teardown.
- `background: "hold"` не даёт доступа к отсутствующим Jinsb-методам `sbh_*` и не заменяет нативные хуки. Для полной совместимости нужен отдельный SpringBoard/SPTM-загрузчик.
- `hold` не следует включать для пакетов, которым достаточно `persist`. Это режим для интерактивных оверлеев.
- Если приложение убито из app switcher, JS-cleanup с окнами не гарантируется; native-окна могут оставаться до respring. Для стабильности выключайте оверлей штатной кнопкой.

## Чек-лист для автора оверлея

- [ ] Manifest содержит `"background": "hold"`, `activation: persistent`.
- [ ] Есть `on_cleanup`, снимающий окна/жесты/таймеры.
- [ ] Кнопка закрытия вызывает `backgroundHold(false)` после закрытия окна.
- [ ] На переднем плане проверены открытие, drag, закрытие и повторное открытие.
- [ ] В фоне проверено, что таймеры продолжают идти, а после закрытия в Logs есть `RemoteCall suspended for background`.
- [ ] Выключение пакета снимает эффект и не оставляет окно.
- [ ] После теста нет новых `panic-full-*.ips`, устройство остаётся booted.
