# Цены Kaspi Магазин, Астана, 2026-12-02

Данные: `server/seed/offers/kaspi-astana-2026-12-02.json`, загрузка: `npm run import-offers -- seed/offers/kaspi-astana-2026-12-02.json` (в `server/`).

## Как получены

* Источник — страницы товаров Kaspi Магазин, город Астана. `robots.txt` Kaspi не закрывает страницы товаров (`/shop/p/`), закрывает `/search/`; `Crawl-delay: 10`.
* Каждая страница открыта в браузере по одной; поиск по сайту не использовался (адреса карточек найдены обычным веб-поиском); между страницами списка продавцов — не меньше 10 секунд. Автоматического сборщика нет и не создавался.
* Карточка выбиралась только с тем же товаром: бренд, название, объём; страна производства из характеристик карточки совпадает с производителем (карточки The Ordinary с «Корея» не брались).
* Цена на странице сверялась двумя способами: видимая цена и цена в структурированных данных страницы.

## Какая цена записана

На Kaspi у одного товара десятки продавцов, и минимальная цена часто далека от рынка (Torriden Dive-In: 78 продавцов, от 1 247 до 11 000 ₸). Поэтому:

* **цена = медиана цен всех продавцов карточки** (все страницы списка);
* в заметке предложения: число продавцов, минимум, Q1, медиана, Q3, максимум;
* **`disputed`** (приложение не показывает), если продавцов меньше 3 или Q3/Q1 > 1,6 — цены слишком расходятся, одна цифра вводила бы в заблуждение.

## Итог

| Товар | Объём | Продавцов | Медиана, ₸ | Статус |
|---|---|---|---|---|
| Torriden Dive-In Serum | 50 мл | 78 | 7 439 | verified |
| CeraVe Moisturizing Cream | 340 мл | 14 | 11 912 | verified |
| COSRX Advanced Snail 96 Mucin Power Essence | 100 мл | 10 | 6 919 | verified |
| The Ordinary Niacinamide 10% + Zinc 1% | 60 мл | 4 | 12 499 | verified |
| Beauty of Joseon Relief Sun SPF50+ | 50 мл | 95 | 7 500 | verified |
| Anua Heartleaf 77% Soothing Toner | 250 мл | 26 | 9 500 | verified |
| COSRX BHA Blackhead Power Liquid | 100 мл | 4 | 7 870 | verified |
| The Ordinary Glycolic Acid 7% (теперь Exfoliating Toner) | 240 мл | 12 | 13 975 | verified |
| The Ordinary Retinol 0.5% in Squalane | 30 мл | 3 | 8 100 | verified |
| Klairs Freshly Juiced Vitamin Drop | 35 мл | 3 | 18 390 | verified |
| Skin1004 Madagascar Centella Ampoule | 55 мл | 109 | 6 800 | verified |
| COSRX Low pH Good Morning Gel Cleanser | 150 мл | 7 | 5 500 | verified |
| Round Lab 1025 Dokdo Toner | 500 мл | 22 | 9 550 | verified |
| Mise-en-scène Perfect Serum Shampoo | 680 мл | 17 | 7 390 | verified |
| Maison Margiela Replica Lazy Sunday Morning | 30 мл | 4 | 53 444 | verified |
| Rom&nd Better Than Palette 05 | — | 10 | 12 250 | verified |
| Rom&nd Better Than Palette 03 | — | 12 | 10 145 | verified |
| Rom&nd Better Than Palette 07 | — | 6 | 9 500 | verified |
| Dr.Jart+ Ceramidin Cream | 50 мл | 0 | — | verified: «нет предложений» |
| Beauty of Joseon Glow Serum | 30 мл | 5 | (8 500 / 19 100) | disputed: два кластера цен |
| Missha Magic Cushion Moist Up 21 | 15 г | 36 | (3 599) | disputed: Q3/Q1 = 1,70 |

Не найдено на Kaspi или карточка удалена: Nivea Soft 200 мл (404), Laneige Lip Sleeping Mask 20 г, Isntree Hyaluronic Acid Toner, палетки Rom&nd 00/01/02, тинты Peripera, Rom&nd Juicy Lasting Tint 01, 3CE. Декоративные товары без номера оттенка в каталоге (Heart Jam Glow Lip, Better Than Eyes/Cheek, Glasting Color Gloss, 3CE Blush) не сопоставлялись: цена зависит от оттенка.

Повторная проверка вживую в конце работы (Klairs): цены не изменились.

## Что видно в приложении

* Kaspi — онлайн-магазин без точки на карте (`lat/lng` пустые): на карте его нет, в списке цен вместо расстояния «нет на карте», при сортировке «ближе» он последний.
* Рядом с ценой — объём и оттенок, на который она (`volume_text`, `variant_text` теперь приходят с сервера).
* Ссылка на Kaspi хранится, но не показывается: в `assets/catalog/source_policy.json` ссылки для Kaspi «не подтверждены».
* Цена старше 2 дней показывается как «Цена на момент последней проверки» с датой.

## Найденные неточности каталога (не исправлены здесь)

* Палетки Rom&nd 02, 03, 07: `source_url` состава ведёт на страницу палетки 01 (Pampas Garden) — состав, вероятно, скопирован.
* «Juicy Lasting Tint 01 Pomelo Skin»: у rom&nd №01 Pomelo Skin — в линейке THE Juicy Lasting Tint, не в оригинальной.

## Цвета оттенков

Производители (rom&nd, Peripera, Missha) на официальных сайтах дают только названия оттенков, без числовых цветов. Снимать цвет с фото образцов — это приблизительный цвет и чужие изображения; поэтому проверенных цветов оттенков не добавлено, статус `legacy_estimate` остаётся.

## Обновление цен (добавлено 2026-12-03)

Проверенная цена в приложении через 2 дня показывается как «Цена на момент последней проверки». Какие цены пора перепроверить, показывает команда (в `server/`, нужна `DATABASE_URL`):

```
npm run due-offers          # старше 2 дней
npm run due-offers -- 7     # старше 7 дней
```

Она только выводит список (возраст, товар, объём, магазин, цена, ссылка на карточку) и ничего не скачивает. Перепроверка — вручную, по тем же правилам: все продавцы карточки в Астане, медиана; меньше 3 продавцов или Q3/Q1 > 1,6 → disputed. Новые цены — новым файлом в `server/seed/offers/` и `npm run import-offers`.

Добавлено 2026-12-03: Vichy Dercos против перхоти для нормальных и жирных волос, 390 мл — медиана 15 345 ₸ (19 продавцов, Q3/Q1 = 1,20), файл `kaspi-astana-2026-12-03-dandruff.json`. Kérastase Chroma Absolu Bain Riche — на карточке Kaspi в Астане предложений не было, цена не записана.

## Меньшие объёмы (2026-12-03)

`assets/catalog/smaller_sizes.json` — отдельные карточки меньшего объёма того же товара, чтобы попробовать перед покупкой полного. Те же правила: все продавцы в Астане, медиана; спорные не попадают в файл. На странице товара — блок «Меньший объём, чтобы попробовать».

- CeraVe Moisturizing Cream 50 мл — медиана 1 466 ₸ (14 продавцов, Q3/Q1 = 1,34).
- Не вошли: Anua Heartleaf 77% 150 мл (Q3/Q1 = 2,62, спорная), Laneige Lip Sleeping Mask 3 г (на Kaspi две формулы, неизвестно, какая наша).

Эти цены лежат в приложении, а не на сервере, поэтому `due-offers` их не показывает; дата проверки видна в карточке.

## Цвет оттенка с сайта бренда (2026-12-03)

THE Juicy Lasting Tint 01 Pomelo Skin: цвет кружка оттенка на romandbeauty.com (артикул UTJT01) — rgb(183 95 79), статус `swatch_sampled` («с образца на сайте производителя, приблизительно»). У Peripera (официальный магазин clubclio.co.kr) кружков с цветом нет, оттенки не менялись.
