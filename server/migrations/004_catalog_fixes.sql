-- Step 4: catalog fixes found on 2026-12-03. "Pomelo Skin" is shade 01 of
-- rom&nd THE Juicy Lasting Tint (the newer line), not of the original Juicy
-- Lasting Tint: the product keeps its id, only the name changes. The app
-- matches offers by brand + name, so both sides must use the same name.
UPDATE products SET name = 'THE Juicy Lasting Tint 01 Pomelo Skin'
 WHERE name = 'Juicy Lasting Tint 01 Pomelo Skin'
   AND brand_id = (SELECT id FROM brands WHERE name = 'Rom&nd')
   AND NOT EXISTS (SELECT 1 FROM products WHERE name = 'THE Juicy Lasting Tint 01 Pomelo Skin');
