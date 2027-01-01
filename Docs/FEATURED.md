# Featured-лента Sileo-lite

Первая вкладка приложения загружает контент из `site/featured.json` в main-ветке
GitHub. Сначала запрашивается GitHub Contents API (авторитетный ответ), затем
raw-URL как fallback; это защищает от устаревшего edge-кеша после публикации.
Баннеры, секции и избранные твики можно менять **без пересборки IPA и без
публикации сайта**. Приложение перечитывает JSON при показе вкладки, но не чаще
одного раза в 3 минуты (защита лимита GitHub API); встроенный seed и последняя
удачная копия в UserDefaults не дают вкладке остаться пустой без сети.

Это **постоянно доступный канал контента**: текущая лента содержит нативные
баннеры Gravity / Icon Shapes / SpringBoard Layout, секции «Системные» и
«Атмосфера» и строки пакетов; её можно менять в любой момент. Приложение не
требует пересборки, публикации IPA или ручного обновления ленты — достаточно
изменить JSON в `main`.

> **v2.1.0 (build 58):** лента обновлена под 2.1.0 — SystemUI, Developer Studio, Premium Library и классические визуалы. Первый экран переработан в стиле оригинального Sileo:
> крупные нативные баннеры, секции с аккуратной типографикой и строки пакетов.
> `FeaturedAnnouncementsView` в текущей ленте не используется — вместо
> «нейросеточных карточек» показаны оригинальные компоненты Sileo. Встроенный
> `FeaturedLocal.json` служит стартовым seed/fallback; при каждом показе
> вкладка запрашивает опубликованный `site/featured.json` и обновляет кеш.

## Как поменять содержимое

1. Откройте `site/featured.json` в GitHub и нажмите **Edit**.
2. Измените текст, порядок или набор карточек/баннеров. Новые картинки кладите
   в `site/assets/` и ссылайтесь на них по raw-URL:
   `https://raw.githubusercontent.com/HayaraLV/Sileo-lite/main/site/assets/<file>`.
3. Сохраните изменения в `main`. Следующее открытие вкладки **Featured** в
   приложении подхватит новую версию. Перезапуск приложения не требуется;
   обновление из App Store/TestFlight тоже не нужно.
4. Если меняете структуру (новые типы карточек), проверьте JSON и то, что
   используются существующие классы из списка ниже.

## Формат

Корень — `FeaturedStackView` с массивом `views`. Каждый элемент — один из
поддерживаемых классов:

| `class` | Назначение | Основные поля |
|---|---|---|
| `FeaturedHeaderView` | Заголовок секции | `title`, опционально `subtitle` |
| `FeaturedBannersView` | Горизонтальные баннеры | `itemSize`, `itemCornerRadius`, `banners` |
| `FeaturedAnnouncementsView` | Карточки объявлений/репозиториев | `items` |
| `FeaturedPackageView` | Строка пакета с кнопкой Install/Open | `package`, `packageIcon`, `packageName`, `packageAuthor`, `repoName` |
| `FeaturedButtonView` | Текстовая кнопка-ссылка | `text`, `action`, `isLink`, `openExternal` |

`FeaturedAnnouncementsView` остаётся поддерживаемым для обратной совместимости,
но в ленте v2.0.0 не используется: первый экран собран из нативных баннеров,
заголовков секций и строк пакетов в стиле оригинального Sileo.

Баннер: `url` (картинка), `title`, опционально `package` (ID пакета из
каталога). Нажатие на баннер открывает карточку пакета.

Карточка в `FeaturedAnnouncementsView.items`:

```json
{
  "icon": "sparkles",
  "title": "Что нового",
  "body": "Текст объявления.",
  "buttonTitle": "Открыть источники",
  "action": "openSources"
}
```

`icon` (имя SF Symbol), `buttonTitle` и `action` опциональны. Поддерживаемые действия:

- `openSources` — переключиться на вкладку Sources;
- `openPackages` — переключиться на вкладку Packages;
- `https://...` — открыть страницу во встроенном Safari;
- `mailto:...` — открыть почту.

Корневой объект также может содержать `minVersion` (минимальная версия
приложения; сейчас `1.0.0`).

## Пример

```json
{
  "minVersion": "1.0.0",
  "class": "FeaturedStackView",
  "views": [
    {"class": "FeaturedHeaderView", "title": "Sileo-lite", "subtitle": "Твики для iOS 27"},
    {
      "class": "FeaturedAnnouncementsView",
      "items": [
        {
          "icon": "sparkles",
          "title": "Новое объявление",
          "body": "Текст, который появится в приложении без его обновления.",
          "buttonTitle": "Открыть пакеты",
          "action": "openPackages"
        }
      ]
    }
  ]
}
```

Рабочий файл со всеми секциями — `site/featured.json`. Картинки для текущей
ленты: `featured-gravity.png`, `featured-shapes.png`, `featured-tools.png`,
`featured-statusclock.png`, `featured-statusbarcolors.png` и
`featured-islandglow.png`.
