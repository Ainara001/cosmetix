'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');

const { SKIP, createTestDb } = require('../testkit/db');
const { importOffers } = require('../db/import_offers');
const { dueOffers, formatDue } = require('../db/due_offers');

const OFFERS = path.join(__dirname, '..', 'seed', 'offers');
const NOW = Date.UTC(2026, 11, 3, 12, 0, 0);

test('formatDue: says so when nothing is due', () => {
  assert.equal(formatDue([]), 'no offers are due for a re-check');
});

test('due-offers: lists only checks older than N days, oldest first, the new hair products load', { skip: SKIP }, async (t) => {
  const db = await createTestDb();
  t.after(() => db.drop());
  await importOffers(db.pool, path.join(OFFERS, 'kaspi-astana-2026-12-02.json'), { now: NOW });
  await importOffers(db.pool, path.join(OFFERS, 'kaspi-astana-2026-12-03-hair.json'), { now: NOW });
  await importOffers(db.pool, path.join(OFFERS, 'kaspi-astana-2026-12-03-dandruff.json'), { now: NOW });

  // right after the checks nothing is due
  assert.deepEqual(await dueOffers(db.pool, { now: NOW }), []);

  // three days later every check of 2026-12-02 and 2026-12-03 is due
  const later = NOW + 3 * 86400000;
  const due = await dueOffers(db.pool, { now: later });
  const total = (await db.pool.query(
    "SELECT count(*)::int AS n FROM store_offers WHERE verification IN ('verified','disputed')",
  )).rows[0].n;
  assert.equal(due.length, total);
  for (let i = 1; i < due.length; i++) {
    assert.ok(due[i - 1].checkedAt <= due[i].checkedAt);
  }
  const vichy = due.find((o) => o.brand === 'Vichy');
  assert.equal(vichy.price, 15345);
  assert.equal(vichy.volumeText, '390 мл');
  assert.match(vichy.url, /^https:\/\/kaspi\.kz\/shop\/p\//);
  assert.match(formatDue(due), /Vichy Dercos Anti-Dandruff Shampoo Normal to Oily Hair, 390 мл/);

  // a longer window leaves the later checks out
  const older = await dueOffers(db.pool, { now: later, days: 4 });
  assert.ok(older.length < due.length);
  assert.ok(older.every((o) => o.ageDays >= 4 && o.checkedAt < '2026-12-02T12'));

  await assert.rejects(() => dueOffers(db.pool, { days: 0 }), /positive/);
});
