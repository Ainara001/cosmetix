'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const { SKIP, createTestDb, boot } = require('../testkit/db');
const { importOffers } = require('../db/import_offers');

const FILE = path.join(__dirname, '..', 'seed', 'offers', 'kaspi-astana-2026-12-02.json');
const NOW = Date.UTC(2026, 11, 2, 12, 0, 0);

test('the Kaspi files: every row is valid, sourced and follows the spread rule', () => {
  const dir = path.dirname(FILE);
  const rows = [];
  for (const f of fs.readdirSync(dir).filter((x) => x.endsWith('.json'))) {
    const doc = JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8'));
    assert.ok(doc.checkedBy, f);
    rows.push(...doc.offers);
  }
  for (const o of rows) {
    assert.equal(o.storeName, 'Kaspi Магазин');
    assert.equal(o.method, 'manual_site');
    assert.match(o.url, /^https:\/\/kaspi\.kz\/shop\/p\//);
    assert.ok(o.source.trim());
    if (o.price !== null) {
      const n = Number(o.source.match(/(\d+) продавц/)[1]);
      const [q1, q3] = [/Q1 (\d+)/, /Q3 (\d+)/].map((r) => Number(o.note.match(r)[1]));
      const ok = n >= 3 && q3 / q1 <= 1.6;
      assert.equal(o.verification, ok ? 'verified' : 'disputed', `${o.brand} ${o.productName}`);
      assert.equal(Number(o.note.match(/медиана (\d+)/)[1]), o.price);
    } else {
      assert.equal(o.availability, 'out_of_stock');
    }
  }
});

test('import-offers: names resolve, the online shop has no position, disputed stays out of the app', { skip: SKIP }, async (t) => {
  const db = await createTestDb();
  t.after(() => db.drop());
  const kaspi = await db.pool.query(
    "SELECT lat, lng FROM stores WHERE name = 'Kaspi Магазин' AND address = 'Онлайн, доставка по Астане'",
  );
  assert.equal(kaspi.rowCount, 1);
  assert.equal(kaspi.rows[0].lat, null);

  const n = await importOffers(db.pool, FILE, { now: NOW });
  const doc = JSON.parse(fs.readFileSync(FILE, 'utf8'));
  assert.equal(n, doc.offers.length);
  // twice: replaced, not duplicated
  await importOffers(db.pool, FILE, { now: NOW });
  const count = await db.pool.query('SELECT count(*)::int AS n FROM store_offers');
  assert.equal(count.rows[0].n, doc.offers.length);

  const app = await boot({ pool: db.pool, now: () => NOW });
  t.after(() => app.close());
  const r = await app.call('/v1/catalog/offers');
  assert.equal(r.status, 200);
  const verified = doc.offers.filter((o) => o.verification === 'verified');
  assert.equal(r.data.items.length, verified.length);
  const torriden = r.data.items.find((i) => i.productName === 'Dive-In Serum');
  assert.equal(torriden.price, 7439);
  assert.equal(torriden.storeName, 'Kaspi Магазин');
  assert.equal(torriden.storeAddress, 'Онлайн, доставка по Астане');
  assert.ok(!r.data.items.some((i) => i.productName === 'Glow Serum: Propolis + Niacinamide'));
});

test('import-offers: one bad row writes nothing', { skip: SKIP }, async (t) => {
  const db = await createTestDb();
  t.after(() => db.drop());
  const doc = JSON.parse(fs.readFileSync(FILE, 'utf8'));
  doc.offers.push({ ...doc.offers[0], productName: 'No Such Product' });
  const tmp = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'cx-offers-')), 'bad.json');
  fs.writeFileSync(tmp, JSON.stringify(doc));
  await assert.rejects(importOffers(db.pool, tmp, { now: NOW }), /not found/);
  const count = await db.pool.query('SELECT count(*)::int AS n FROM store_offers');
  assert.equal(count.rows[0].n, 0);
});

test('migration 003 adds the online shop to a catalog that already has shops', { skip: SKIP }, async (t) => {
  const db = await createTestDb();
  t.after(() => db.drop());
  await db.pool.query("DELETE FROM stores WHERE name = 'Kaspi Магазин'");
  await db.pool.query("DELETE FROM schema_migrations WHERE name = '003_online_stores.sql'");
  const { migrate } = require('../db/migrate');
  await migrate(db.pool);
  const r = await db.pool.query("SELECT count(*)::int AS n FROM stores WHERE name = 'Kaspi Магазин'");
  assert.equal(r.rows[0].n, 1);
});
