'use strict';

const fs = require('node:fs');

const { parseOffer } = require('../routes/offers');

/**
 * Loads a file of offers that a person checked (server/seed/offers/*.json):
 * `{ checkedBy, offers: [{ brand, productName, storeName, storeAddress, ...offer }] }`.
 * Products and shops are found by their names (as the app matches them), every
 * row is validated by the same parseOffer as the admin panel, and the whole
 * file is written in one transaction: a single bad row changes nothing.
 * Returns the number of rows written.
 */
async function importOffers(pool, file, { now = Date.now() } = {}) {
  const doc = JSON.parse(fs.readFileSync(file, 'utf8'));
  if (!doc || !Array.isArray(doc.offers) || doc.offers.length === 0) {
    throw new Error('The file has no "offers"');
  }
  const checkedBy = typeof doc.checkedBy === 'string' && doc.checkedBy.trim()
    ? doc.checkedBy.trim()
    : null;
  if (!checkedBy) throw new Error('The file must say who checked the offers ("checkedBy")');
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    let n = 0;
    for (const [i, row] of doc.offers.entries()) {
      const { brand, productName, storeName, storeAddress, ...rest } = row;
      const p = await client.query(
        `SELECT p.id FROM products p JOIN brands b ON b.id = p.brand_id
          WHERE b.name = $1 AND p.name = $2`,
        [brand, productName],
      );
      if (p.rowCount !== 1) throw new Error(`row ${i + 1}: product "${brand} ${productName}" not found`);
      const s = await client.query('SELECT id FROM stores WHERE name = $1 AND address = $2', [
        storeName,
        storeAddress,
      ]);
      if (s.rowCount !== 1) throw new Error(`row ${i + 1}: shop "${storeName}, ${storeAddress}" not found`);
      let o;
      try {
        o = parseOffer({ ...rest, productId: p.rows[0].id, storeId: s.rows[0].id }, now);
      } catch (e) {
        throw new Error(`row ${i + 1}: ${e.message}`);
      }
      await client.query(
        `INSERT INTO store_offers
           (product_id, store_id, city, price, old_price, availability, url, url_kind,
            volume_text, variant_text, source, method, verification, checked_at, checked_by, note)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16)
         ON CONFLICT (product_id, store_id) DO UPDATE SET
           city = EXCLUDED.city, price = EXCLUDED.price, old_price = EXCLUDED.old_price,
           availability = EXCLUDED.availability, url = EXCLUDED.url, url_kind = EXCLUDED.url_kind,
           volume_text = EXCLUDED.volume_text, variant_text = EXCLUDED.variant_text,
           source = EXCLUDED.source, method = EXCLUDED.method, verification = EXCLUDED.verification,
           checked_at = EXCLUDED.checked_at, checked_by = EXCLUDED.checked_by, note = EXCLUDED.note,
           updated_at = now()`,
        [o.productId, o.storeId, o.city, o.price, o.oldPrice, o.availability, o.url, o.urlKind,
          o.volumeText, o.variantText, o.source, o.method, o.verification, o.checkedAt,
          checkedBy, o.note],
      );
      n++;
    }
    await client.query('COMMIT');
    return n;
  } catch (e) {
    await client.query('ROLLBACK');
    throw e;
  } finally {
    client.release();
  }
}

module.exports = { importOffers };
