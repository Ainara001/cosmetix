-- Step 5 (2026-12-03): the first hair product with a composition from its
-- maker's page. Only for a catalog that is already seeded: a fresh database
-- gets it from seed/catalog.json (id 39).
INSERT INTO brands (name)
SELECT 'Moroccanoil'
 WHERE EXISTS (SELECT 1 FROM products)
   AND NOT EXISTS (SELECT 1 FROM brands WHERE name = 'Moroccanoil');

INSERT INTO categories (name)
SELECT 'Волосы'
 WHERE EXISTS (SELECT 1 FROM products)
   AND NOT EXISTS (SELECT 1 FROM categories WHERE name = 'Волосы');

INSERT INTO products (brand_id, category_id, name, zone, price, art, color,
                      description, natural_percent, inci, source_url)
SELECT (SELECT id FROM brands WHERE name = 'Moroccanoil'),
       (SELECT id FROM categories WHERE name = 'Волосы'),
       'Moroccanoil Treatment Original', '', 0, 'bottle', 4294243541,
       'Масло для волос с аргановым маслом: по словам производителя, для всех типов волос, уменьшает пушистость, облегчает расчёсывание и добавляет блеск.',
       0,
       'Cyclomethicone, Dimethicone, Argania Spinosa (Argan) Kernel Oil, Parfum/Fragrance, Linum Usitatissimum (Linseed) Seed Extract, CI 26100 (Red 17), CI 47000 (Yellow 11)',
       'https://ca.moroccanoil.com/products/moroccanoil-treatment-original'
 WHERE EXISTS (SELECT 1 FROM products)
   AND NOT EXISTS (SELECT 1 FROM products WHERE name = 'Moroccanoil Treatment Original');

INSERT INTO product_traits (product_id, kind, value, source)
SELECT p.id, 'tag', t.v, 'seed'
  FROM products p,
       (VALUES ('fragrance'), ('hair_type:oily'), ('hair_type:normal'),
               ('hair_type:dry'), ('hair_type:mixed'), ('hair_concern:frizz')) AS t(v)
 WHERE p.name = 'Moroccanoil Treatment Original'
ON CONFLICT DO NOTHING;
