# Sileo-lite v1.0.5 (build 23) — Trying support A19

> **Unsigned IPA и kernel-функции.** Приложенный IPA не подписан и не устанавливается обычным способом на заблокированный iPhone. Kernel R/W, RemoteCall и JS-твики могут перезапустить SpringBoard, вызвать kernel panic или потерю данных. Используйте тестовое устройство и backup.

**Поддержка:** устройства на **iOS 27.0–27.2.1**. Протестировано на **iPhone 14 Pro (iOS 27.2.1)**. Профили и runtime для A19 (iPhone 17 Pro Max / iPhone Air, семейство iPhone18,x) добавлены, но на физическом A19-устройстве не проверялись.

## Изменения в v1.0.5 (build 23)

- **Попытка поддержки A19.** Интегрированы runtime и шаблоны Terminus/Cyanide и обновлённые профили RemoteCall; в приложение встроены 585 подписанных профилей с блоком `terminus_port`, включая iPhone18,x (24A/24B).
- **Обновлённые профили и RemoteCall.** Синхронизированы `offsets_profile`, `libkrw`, `RemoteCall`, VFS/SBX и вспомогательные модули с актуальным Larp-iOS; сохранены локальные исправления стабильности (MTE fallback и пейсинг загрузки ANE).
- **Сборка.** Проект перегенерирован через XcodeGen, профили и шаблоны Terminus включены в ресурсы бандла.

## Проверка

- Debug-сборка 1.0.5 (`CFBundleVersion 23`) собрана, установлена и запущена на физическом **iPhone 14 Pro (iOS 27.2.1)**; внутри бандла 585 профилей.
- A19-устройство для проверки недоступно.

Предыдущие изменения см. в [`Docs/RELEASE_NOTES_v1.0.4.md`](RELEASE_NOTES_v1.0.4.md), [`Docs/RELEASE_NOTES_v1.0.3.md`](RELEASE_NOTES_v1.0.3.md), [`Docs/RELEASE_NOTES_v1.0.2.md`](RELEASE_NOTES_v1.0.2.md), [`Docs/RELEASE_NOTES_v1.0.1.md`](RELEASE_NOTES_v1.0.1.md) и [`Docs/RELEASE_NOTES_v1.0.0.md`](RELEASE_NOTES_v1.0.0.md).
