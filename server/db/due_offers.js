'use strict';

/** A checked price older than this is "the price at the last check" in the app. */
const DEFAULT_DAYS = 2;

/**
 * The verified and disputed offers whose last check is older than `days`:
 * the list a person goes through to look at the shop pages again (by hand, by
 * the same rules as the offer files). Nothing is fetched here. Oldest first.
 */
async function dueOffers(pool, { days = DEFAULT_DAYS, now = Date.now() } = {}) {
  if (!(days > 0)) throw new Error('"days" must be a positive number');
  const before = new Date(now - days * 86400000);
  const r = await pool.query(
    `SELECT b.name AS brand, p.name AS product, s.name AS store, o.city, o.url,
            o.volume_text, o.price, o.verification, o.checked_at
       FROM store_offers o
       JOIN products p ON p.id = o.product_id
       JOIN brands b ON b.id = p.brand_id
       JOIN stores s ON s.id = o.store_id
      WHERE o.verification IN ('verified', 'disputed') AND o.checked_at < $1
      ORDER BY o.checked_at, b.name, p.name`,
    [before],
  );
  return r.rows.map((x) => ({
    brand: x.brand,
    product: x.product,
    store: x.store,
    city: x.city,
    url: x.url,
    volumeText: x.volume_text,
    price: x.price,
    verification: x.verification,
    checkedAt: x.checked_at.toISOString(),
    ageDays: Math.floor((now - x.checked_at.getTime()) / 86400000),
  }));
}

/** One line per offer, for the terminal. */
function formatDue(rows) {
  if (rows.length === 0) return 'no offers are due for a re-check';
  return rows
    .map((o) => {
      const price = o.price === null ? 'нет цены' : `${o.price} ₸`;
      const vol = o.volumeText ? `, ${o.volumeText}` : '';
      return `${o.ageDays} дн. | ${o.brand} ${o.product}${vol} | ${o.store}, ${o.city} | ${price} (${o.verification}) | ${o.url || 'без ссылки'}`;
    })
    .join('\n');
}

module.exports = { dueOffers, formatDue, DEFAULT_DAYS };
