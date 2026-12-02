-- Step 3: shops without a place on the map (online marketplaces). Their
-- position is NULL: the app does not put them on the map and shows "online"
-- instead of a distance. Added only to a catalog that is already seeded (a
-- fresh database gets it from db/seed.js after the seeded shops, so the
-- explicit ids of the seed are not taken).
INSERT INTO stores (name, chain, address, lat, lng, hours, source)
SELECT 'Kaspi Магазин', 'Kaspi', 'Онлайн, доставка по Астане', NULL, NULL, '', 'kaspi.kz'
 WHERE EXISTS (SELECT 1 FROM stores)
   AND NOT EXISTS (SELECT 1 FROM stores
                    WHERE name = 'Kaspi Магазин' AND address = 'Онлайн, доставка по Астане');
