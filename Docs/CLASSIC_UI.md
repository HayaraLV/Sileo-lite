# Classic Sileo UI

`Sileo-liteClassic` — отдельная локальная цель, которая собирает оригинальный интерфейс Sileo из `Sileo-lite/Sources/Sileo/UI` с текущими Core, SileoCompat, движком и настройками Sileo-lite. Модуль цели — `Sileo`, поэтому оригинальные storyboard/xib загружаются без переименования.

Текущий экран Settings взят из SileoUIKit, чтобы в Classic остались **Plan**, **Import License**, **Key Manager**, **Developer Studio** и остальные функции. Остальные экраны используют оригинальные исходники Sileo; совместимость с текущим backend восстановлена точечными правками (`RepoManager` async-вызовы, импорт UniformTypeIdentifiers/LNPopupController, безопасный tint для Featured/Depiction).

Локальная сборка: `Sileo-lite-Classic-v2.3.0-build60-unsigned.ipa`; подписанная отладочная версия проверена запуском на iPhone 14 Pro (bundle `hayara.sileolitetest`). Это отдельное приложение, а не переключатель внутри Reborn. Полный runtime-переключатель двух UI потребует отдельного модуля Classic UI и общего backend-слоя.
