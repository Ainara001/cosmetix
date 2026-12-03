-- Step 6 (2026-12-03): two hair products with compositions from their makers'
-- pages (a dandruff shampoo and a colour-treated hair shampoo). Only for a
-- catalog that is already seeded: a fresh database gets them from
-- seed/catalog.json (ids 40 and 41).

INSERT INTO brands (name)
SELECT 'Vichy'
 WHERE EXISTS (SELECT 1 FROM products)
   AND NOT EXISTS (SELECT 1 FROM brands WHERE name = 'Vichy');

INSERT INTO products (brand_id, category_id, name, zone, price, art, color,
                      description, natural_percent, inci, source_url)
SELECT (SELECT id FROM brands WHERE name = 'Vichy'),
       (SELECT id FROM categories WHERE name = 'Волосы'),
       'Dercos Anti-Dandruff Shampoo Normal to Oily Hair', '', 0, 'bottle', 4293127926,
       'Шампунь против перхоти для нормальных и жирных волос с 1% дисульфида селена и 1% салициловой кислоты: по словам производителя, устраняет перхоть и уменьшает зуд кожи головы.',
       0,
       'Selenium Sulfide 1%, Aqua, Sodium Laureth Sulfate, Glycol Distearate, Coco-Betaine, Glycerin, Dimethicone, Salicylic Acid, Parfum, Sodium Chloride, PPG-5-Ceteth-20, Citric Acid, Sodium Hydroxide, Carbomer, Sodium Benzoate, Tocopheryl Acetate, Menthol, 2-Oleamido-1,3-Octadecanediol, CI 47005',
       'https://www.vichy.ca/en_CA/DERCOS-ANTI-DANDRUFF-NORMAL-OILY.html'
 WHERE EXISTS (SELECT 1 FROM products)
   AND NOT EXISTS (SELECT 1 FROM products WHERE name = 'Dercos Anti-Dandruff Shampoo Normal to Oily Hair');

INSERT INTO product_traits (product_id, kind, value, source)
SELECT p.id, 'tag', t.v, 'seed'
  FROM products p,
       (VALUES ('fragrance'), ('hair_type:oily'), ('hair_type:normal'), ('hair_concern:dandruff')) AS t(v)
 WHERE p.name = 'Dercos Anti-Dandruff Shampoo Normal to Oily Hair'
ON CONFLICT DO NOTHING;

INSERT INTO brands (name)
SELECT 'Kérastase'
 WHERE EXISTS (SELECT 1 FROM products)
   AND NOT EXISTS (SELECT 1 FROM brands WHERE name = 'Kérastase');

INSERT INTO products (brand_id, category_id, name, zone, price, art, color,
                      description, natural_percent, inci, source_url)
SELECT (SELECT id FROM brands WHERE name = 'Kérastase'),
       (SELECT id FROM categories WHERE name = 'Волосы'),
       'Chroma Absolu Bain Riche Chroma Respect Shampoo', '', 0, 'bottle', 4294171092,
       'Шампунь для окрашенных волос средней и большой толщины с молочной кислотой и центеллой: по словам производителя, защищает цвет от вымывания и уменьшает пушистость.',
       0,
       'Aqua / Water / Eau, Sodium C14-16 Olefin Sulfonate, Cocamidopropyl Betaine, Laureth-5 Carboxylic Acid, Sodium Chloride, Caprylyl/Capryl Glucoside, Sodium Hydroxide, Citric Acid, Hexylene Glycol, Sodium Benzoate, PEG-55 Propylene Glycol Oleate, Propylene Glycol, Salicylic Acid, Polyquaternium-67, Benzoic Acid, Linalool, Limonene, Centella Asiatica Extract, Lactic Acid, CI 17200 / Red 33, CI 19140 / Yellow 5, Parfum / Fragrance',
       'https://www.kerastase-usa.com/collections/chroma-absolu/bain-riche-chroma-respect-shampoo.html'
 WHERE EXISTS (SELECT 1 FROM products)
   AND NOT EXISTS (SELECT 1 FROM products WHERE name = 'Chroma Absolu Bain Riche Chroma Respect Shampoo');

INSERT INTO product_traits (product_id, kind, value, source)
SELECT p.id, 'tag', t.v, 'seed'
  FROM products p,
       (VALUES ('fragrance'), ('hair_concern:colored'), ('hair_concern:frizz')) AS t(v)
 WHERE p.name = 'Chroma Absolu Bain Riche Chroma Respect Shampoo'
ON CONFLICT DO NOTHING;
