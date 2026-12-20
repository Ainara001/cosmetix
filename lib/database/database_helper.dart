import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'package:cosmetix/core/utils/app_paths.dart';

import 'seed_data.dart';

/// Owns the SQLite connection: creates the schema, seeds demo data and
/// handles database versioning.
class DatabaseHelper {
  /// [path] is only set in tests (use `inMemoryDatabasePath`).
  DatabaseHelper({this.path});

  static const dbName = 'cosmetix.db';

  /// Increase this number and extend [_onUpgrade] when the schema changes.
  static const dbVersion = 32;

  final String? path;
  Database? _db;

  /// TESTS ONLY: runs after the demo data is created (fresh install and the
  /// demo reset). The tests that exercise the cart and the shop screens use it
  /// to add verified shop offers; the app itself never sets it, so a real
  /// install has NO shop prices until a person verifies some.
  static Future<void> Function(DatabaseExecutor db)? afterSeed;

  Future<Database> get database async => _db ??= await _open();

  Future<Database> _open() async {
    final dbPath = path ?? join(await getDatabasesPath(), dbName);
    return openDatabase(
      dbPath,
      version: dbVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  /// Fresh install: the original (v3) tables, then the same migrations an
  /// existing database goes through, then the demo data.
  Future<void> _onCreate(Database db, int version) async {
    for (final sql in schemaV3) {
      await db.execute(sql);
    }
    await _migrate(db, 3, version);
    await SeedData.insertAll(db);
    await afterSeed?.call(db);
  }

  /// Safe upgrade: runs the migrations one by one, user data is never dropped.
  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) =>
      _migrate(db, oldVersion, newVersion);

  Future<void> _migrate(Database db, int from, int to) async {
    for (var v = from + 1; v <= to; v++) {
      await _migrations[v]!(db);
    }
  }

  /// Version -> migration. Version 3 is the first step for databases created
  /// by older builds (v1/v2 only differed by demo data and one column).
  static final Map<int, Future<void> Function(Database)> _migrations = {
    3: (db) async {
      await _addColumn(db, 'reviews', 'photo_path', 'TEXT');
    },
    4: (db) async {
      await _addColumn(db, 'users', 'avatar_path', 'TEXT');
      await _addColumn(
        db,
        'users',
        'beauty_source',
        "TEXT NOT NULL DEFAULT 'questionnaire'",
      );
      await _addColumn(db, 'users', 'beauty_confidence', 'REAL');
      await _addColumn(db, 'users', 'beauty_analyzed_at', 'INTEGER');
      await _addColumn(db, 'users', 'beauty_completed_at', 'INTEGER');
      for (final sql in _schemaV4) {
        await db.execute(sql);
      }
      await SeedData.backfillProductTraits(db);
    },
    5: (db) async {
      await _addColumn(
        db,
        'orders',
        'bonus_spent',
        'INTEGER NOT NULL DEFAULT 0',
      );
    },
    6: (db) async {
      for (final sql in _schemaV6) {
        await db.execute(sql);
      }
      await _addColumn(db, 'reactions', 'photo_path', 'TEXT');
      await _addColumn(db, 'users', 'preferences', "TEXT NOT NULL DEFAULT ''");
      await _addColumn(
        db,
        'users',
        'reco_use_history',
        'INTEGER NOT NULL DEFAULT 0',
      );
    },
    7: (db) async {
      await _addColumn(db, 'products', 'inci', "TEXT NOT NULL DEFAULT ''");
      await _addColumn(
        db,
        'products',
        'source_url',
        "TEXT NOT NULL DEFAULT ''",
      );
      await SeedData.applyRealCatalog(db);
    },
    8: (db) async {
      await _addColumn(db, 'products', 'shade', 'INTEGER');
      await SeedData.applyShades(db);
    },
    9: (db) async {
      await _addColumn(db, 'stores', 'lat', 'REAL');
      await _addColumn(db, 'stores', 'lng', 'REAL');
      await _addColumn(db, 'stores', 'chain', "TEXT NOT NULL DEFAULT ''");
      await _addColumn(db, 'stores', 'hours', "TEXT NOT NULL DEFAULT ''");
      await _addColumn(db, 'stores', 'source', "TEXT NOT NULL DEFAULT 'demo'");
      await _addColumn(db, 'product_prices', 'qty', 'INTEGER');
      await _addColumn(
        db,
        'product_prices',
        'source',
        "TEXT NOT NULL DEFAULT 'demo'",
      );
      await _addColumn(db, 'product_prices', 'updated_at', 'INTEGER');
      await SeedData.applyRealStores(db);
    },
    10: (db) async {
      await SeedData.applyNewProducts(db);
    },
    // palettes by number, more tints, serums, toners (same idempotent step)
    11: (db) async {
      await SeedData.applyNewProducts(db);
    },
    // the colour circles of the shade picker: shade colours of the new
    // palettes are the hand-picked ones (writes the same map again)
    12: (db) async {
      await SeedData.applyShades(db);
    },
    // year of birth (optional): strong actives are limited for children
    13: (db) async {
      await _addColumn(db, 'users', 'birth_year', 'INTEGER');
    },
    // JSON catalog: country of manufacture (with the page that proves it) and
    // the queue of store categories that need a manual look
    14: (db) async {
      await _addColumn(db, 'products', 'country', 'TEXT');
      await _addColumn(db, 'products', 'country_source', 'TEXT');
      for (final sql in _schemaV14) {
        await db.execute(sql);
      }
      await SeedData.applyCountries(db);
    },
    // virtual try-on: how a shade of a catalog product looks on a face (colour
    // with its source and trust level). A new table only; products, cart,
    // favourites and the old `products.shade` are not touched.
    15: (db) async {
      for (final sql in _schemaV15) {
        await db.execute(sql);
      }
      await SeedData.applyTryOn(db);
    },
    // product lines, what is known about each variant of a line, and the
    // separate cells (pans) of a palette. New tables only: products, their ids,
    // prices, cart, favourites, `products.shade` and `product_shades` are not
    // touched. The cells get no colour (it does not exist yet).
    16: (db) async {
      for (final sql in _schemaV16) {
        await db.execute(sql);
      }
      await SeedData.applyCatalogStructure(db);
    },
    // real offers of shops: only prices, stock and links that a person checked
    // (with the source, the way and the time). A new table only; the old
    // `product_prices` rows (demo values) stay in the file but are not shown.
    17: (db) async {
      for (final sql in _schemaV17) {
        await db.execute(sql);
      }
    },
    // offers copied from the server: where a row came from (`local` = entered
    // here, `server` = the last snapshot of the public catalog) and when it was
    // copied. A new snapshot replaces only the `server` rows.
    18: (db) async {
      await _addColumn(
        db,
        'store_offers',
        'origin',
        "TEXT NOT NULL DEFAULT 'local'",
      );
      await _addColumn(db, 'store_offers', 'synced_at', 'INTEGER');
    },
    // the person's own marks on the face zones (what they see, not a
    // diagnosis). A new table only.
    19: (db) async {
      await db.execute(_schemaV19);
    },
    // complexion products (foundation, cushion, BB, CC, concealer) and their
    // shades with the source of every fact. New tables only; user data is not
    // touched.
    20: (db) async {
      for (final sql in _schemaV20) {
        await db.execute(sql);
      }
      await SeedData.applyFoundationShades(db);
    },
    // the skin colour measured on the phone from the person's last reliable
    // photo (CIELAB median of the face zones) and when: only numbers, the
    // photo itself is never stored. Columns added, nothing else touched.
    21: (db) async {
      await _addColumn(db, 'users', 'skin_lab_l', 'REAL');
      await _addColumn(db, 'users', 'skin_lab_a', 'REAL');
      await _addColumn(db, 'users', 'skin_lab_b', 'REAL');
      await _addColumn(db, 'users', 'skin_lab_at', 'INTEGER');
    },
    // seven face-care products of brands sold in Astana (So·Me), with the
    // compositions from the brands' own pages; no photo, price unconfirmed
    29: (db) async {
      await SeedData.applyNewProducts(db);
      // their composition notes (the list is the brand's US/international one)
      await SeedData.applyCatalogFixes(db);
    },
    // the brands' own pack shots for the ten products that showed a generic
    // photo of other products (Moroccanoil ... Medicube)
    30: (db) async {
      await SeedData.applyPhotos(db);
    },
    // hair: straight / wavy / curly in the profile, and six conditioners with
    // the compositions and pack shots from their makers' pages (Moroccanoil,
    // Kérastase); the texture tag only where the maker states it
    31: (db) async {
      await _addColumn(db, 'users', 'hair_texture', "TEXT NOT NULL DEFAULT ''");
      await SeedData.applyNewProducts(db);
      await SeedData.applyCatalogFixes(db);
    },
    // curls: a shampoo and a leave-in cream of Moroccanoil and Kérastase for
    // the hair their makers name, and a hydrating shampoo for normal and dry
    // hair; compositions and pack shots from the makers' pages
    32: (db) async {
      await SeedData.applyNewProducts(db);
      await SeedData.applyCatalogFixes(db);
    },
    // the person's own feedback on products (suited, liked the shade, wants
    // similar ones): it adapts the next picks. A new table only.
    // shade colours taken from the brand's own shade chip (THE Juicy
    // Lasting Tint 01 Pomelo Skin): the catalog colour and the try-on colour
    28: (db) async {
      await SeedData.applyShades(db);
      await SeedData.applyTryOn(db);
      // the line's source is now the official page
      await SeedData.applyCatalogStructure(db);
    },
    // two more hair products with compositions from their makers' pages
    // (dandruff, colour-treated hair) and their composition notes
    27: (db) async {
      await SeedData.applyNewProducts(db);
      await SeedData.applyCatalogFixes(db);
    },
    26: (db) async {
      // hair: the type and the concerns the person gives in the profile
      await _addColumn(db, 'users', 'hair_type', "TEXT NOT NULL DEFAULT ''");
      await _addColumn(
        db,
        'users',
        'hair_concerns',
        "TEXT NOT NULL DEFAULT ''",
      );
      // the first hair product with a composition from its maker
      await SeedData.applyNewProducts(db);
    },
    25: (db) async {
      // catalog fixes: a renamed product keeps its id (favourites, cart,
      // reviews stay), and a note says when a composition is a list given
      // for a whole line, not for this product
      await _addColumn(db, 'products', 'inci_note', 'TEXT');
      await SeedData.applyCatalogFixes(db);
    },
    24: (db) async {
      // reviews: where a review comes from (a person on this phone or the
      // bundled DEMO examples) and the author's skin type and undertone when
      // it was written, so reviews of a similar person can be found
      await _addColumn(db, 'reviews', 'origin', "TEXT NOT NULL DEFAULT 'user'");
      await _addColumn(db, 'reviews', 'skin_type', 'TEXT');
      await _addColumn(db, 'reviews', 'undertone', 'TEXT');
      // the bundled examples were written by nobody (no user)
      await db.execute(
        "UPDATE reviews SET origin = 'demo' WHERE user_id IS NULL",
      );
    },
    23: (db) async {
      // online shops (Kaspi), without a position: their checked offers come
      // from the server
      await SeedData.applyOnlineStores(db);
    },
    22: (db) async {
      await db.execute(_schemaV22);
    },
  };

  static const _schemaV22 = '''
CREATE TABLE IF NOT EXISTS product_feedback (
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  suited INTEGER CHECK (suited IS NULL OR suited IN (0, 1)),
  shade_liked INTEGER CHECK (shade_liked IS NULL OR shade_liked IN (0, 1)),
  want_similar INTEGER CHECK (want_similar IS NULL OR want_similar IN (0, 1)),
  updated_at INTEGER NOT NULL,
  PRIMARY KEY (user_id, product_id)
)''';

  static const _schemaV20 = [
    '''
CREATE TABLE IF NOT EXISTS complexion_products (
  product_id INTEGER PRIMARY KEY REFERENCES products(id) ON DELETE CASCADE,
  type TEXT NOT NULL CHECK (type IN
    ('foundation', 'cushion', 'bb', 'cc', 'concealer')),
  coverage TEXT CHECK (coverage IS NULL OR coverage IN
    ('sheer', 'light', 'medium', 'full')),
  finish TEXT CHECK (finish IS NULL OR finish IN ('matte', 'natural', 'radiant')),
  spf TEXT,
  source_url TEXT NOT NULL,
  checked_at TEXT,
  confidence TEXT NOT NULL CHECK (confidence IN
    ('official_page', 'official_page_unchecked', 'third_party', 'unconfirmed')),
  note TEXT
)''',
    '''
CREATE TABLE IF NOT EXISTS foundation_shades (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  shade_code TEXT NOT NULL,
  shade_name TEXT,
  colour INTEGER CHECK (colour IS NULL OR
    (colour >= 4278190080 AND colour <= 4294967295)),
  lab_l REAL CHECK (lab_l IS NULL OR (lab_l BETWEEN 0 AND 100)),
  lab_a REAL,
  lab_b REAL,
  colour_status TEXT NOT NULL DEFAULT 'missing' CHECK (colour_status IN
    ('missing', 'manufacturer_swatch', 'measured_swatch')),
  colour_source TEXT,
  measurement_ref TEXT,
  undertone TEXT CHECK (undertone IS NULL OR undertone IN
    ('cool', 'neutral', 'warm', 'olive')),
  undertone_source TEXT,
  depth_label TEXT,
  source_url TEXT NOT NULL,
  checked_at TEXT,
  confidence TEXT NOT NULL CHECK (confidence IN
    ('official_page', 'official_page_unchecked', 'third_party', 'unconfirmed')),
  note TEXT,
  UNIQUE (product_id, shade_code),
  CHECK ((colour IS NULL AND lab_l IS NULL) = (colour_status = 'missing')),
  CHECK (colour_status = 'missing' OR colour_source IS NOT NULL),
  CHECK (colour_status <> 'measured_swatch' OR
    (measurement_ref IS NOT NULL AND lab_l IS NOT NULL)),
  CHECK ((lab_l IS NULL) = (lab_a IS NULL) AND (lab_l IS NULL) = (lab_b IS NULL)),
  CHECK (undertone IS NULL OR undertone_source IS NOT NULL)
)''',
    'CREATE INDEX IF NOT EXISTS idx_foundation_shades_product ON foundation_shades(product_id)',
  ];

  static const _schemaV19 = '''
CREATE TABLE IF NOT EXISTS skin_zone_marks (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  zone TEXT NOT NULL CHECK (zone IN
    ('forehead', 'cheek_right', 'cheek_left', 'nose', 'chin')),
  feature TEXT NOT NULL CHECK (feature IN
    ('acne', 'comedones', 'redness', 'post_acne', 'pigmentation', 'scars',
     'pores', 'texture')),
  marked_at INTEGER NOT NULL,
  UNIQUE (user_id, zone, feature)
)''';

  static Future<void> _addColumn(
    Database db,
    String table,
    String column,
    String type,
  ) async {
    final info = await db.rawQuery('PRAGMA table_info($table)');
    if (info.any((r) => r['name'] == column)) return;
    await db.execute('ALTER TABLE $table ADD COLUMN $column $type');
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  /// Deletes all data (and the saved photos) and builds the demo database
  /// again. All-or-nothing: if anything fails the old data stays.
  Future<void> resetDemoData() async {
    final db = await database;
    await db.transaction((txn) async {
      for (final table in _tables.reversed) {
        await txn.execute('DELETE FROM $table');
        await txn.execute("DELETE FROM sqlite_sequence WHERE name = '$table'");
      }
      await SeedData.insertAll(txn);
      await afterSeed?.call(txn);
    });
    await AppPaths.deletePhotos();
  }

  static const _tables = [
    'category_review_queue',
    'product_ai_classification',
    'product_tags',
    'product_concerns',
    'product_undertones',
    'product_color_types',
    'product_skin_types',
    'users',
    'settings',
    'stores',
    'products',
    'product_prices',
    'product_shades',
    'store_offers',
    'product_shade_pans',
    'product_variant_facts',
    'product_lines',
    'favorites',
    'cart_items',
    'orders',
    'order_items',
    'reviews',
    'search_history',
    'ingredients',
    'product_ingredients',
    'blacklist',
    'reactions',
    'chat_messages',
    'my_products',
    'care_steps',
    'care_logs',
    'reaction_history',
    'skin_zone_marks',
  ];

  /// Schema version 17: real offers of shops.
  ///
  /// One row = what is known about ONE product in ONE shop of a city, as of
  /// `checked_at`. Nothing here is a default or a guess:
  /// * `price` is NULL when the price was not confirmed;
  /// * `availability` is `unknown` unless it was really checked;
  /// * `url_kind` says whether the link opens the product (`product`), only a
  ///   search on the shop's site (`search`) or there is no link (`none`);
  /// * `source` says where the information comes from, `method` how it was
  ///   obtained, `verification` how far it can be trusted. The app shows only
  ///   `verified` offers.
  static const _schemaV17 = [
    '''
CREATE TABLE IF NOT EXISTS store_offers (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  store_id INTEGER NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  city TEXT NOT NULL DEFAULT 'Астана',
  price INTEGER CHECK (price IS NULL OR price > 0),
  old_price INTEGER CHECK (old_price IS NULL OR old_price > 0),
  availability TEXT NOT NULL DEFAULT 'unknown' CHECK (availability IN
    ('in_stock', 'out_of_stock', 'unknown')),
  url TEXT,
  url_kind TEXT NOT NULL DEFAULT 'none' CHECK (url_kind IN
    ('product', 'search', 'none')),
  volume_text TEXT,
  variant_text TEXT,
  source TEXT NOT NULL CHECK (length(trim(source)) > 0),
  method TEXT NOT NULL CHECK (method IN
    ('manual_visit', 'manual_site', 'partner_feed', 'official_api',
     'import_file')),
  verification TEXT NOT NULL DEFAULT 'unverified' CHECK (verification IN
    ('verified', 'unverified', 'disputed')),
  checked_at INTEGER NOT NULL,
  checked_by TEXT,
  note TEXT,
  UNIQUE (product_id, store_id),
  CHECK (url_kind = 'none' OR url IS NOT NULL),
  CHECK (url IS NULL OR url LIKE 'https://%' OR url LIKE 'http://%'),
  CHECK (old_price IS NULL OR price IS NULL OR old_price > price),
  CHECK (verification <> 'verified' OR price IS NOT NULL OR
         availability <> 'unknown' OR url_kind = 'product')
)''',
    'CREATE INDEX IF NOT EXISTS idx_offers_product ON store_offers(product_id)',
  ];

  /// Schema version 16: the structure of cosmetic products.
  ///
  /// * `product_lines`: a line ("Better Than Palette") with the source of its
  ///   name and the date it was looked at. `line_key` is the key that
  ///   `product_shades.line_key` already uses.
  /// * `product_variant_facts`: what is known about ONE catalog product (a
  ///   variant such as palette 02): how many cells it has, the source, the date,
  ///   how far it can be trusted. `pan_count` NULL = not established.
  /// * `product_shade_pans`: the cells of a palette. One row per cell, with an
  ///   id that does not depend on the row order (`pan_key`). The colour is NULL
  ///   until a source gives it; `measured_swatch` needs a `measurement_ref`.
  ///   The CHECKs make a colour without a source, a colour with the status
  ///   `missing` and a status without a colour impossible.
  static const _schemaV16 = [
    '''
CREATE TABLE IF NOT EXISTS product_lines (
  line_key TEXT PRIMARY KEY,
  slug TEXT NOT NULL UNIQUE,
  brand TEXT NOT NULL,
  name TEXT NOT NULL,
  kind TEXT NOT NULL,
  source_url TEXT NOT NULL,
  checked_at TEXT,
  confidence TEXT NOT NULL CHECK (confidence IN
    ('official_page', 'official_page_unchecked', 'third_party', 'unconfirmed')),
  note TEXT
)''',
    '''
CREATE TABLE IF NOT EXISTS product_variant_facts (
  product_id INTEGER PRIMARY KEY REFERENCES products(id) ON DELETE CASCADE,
  pan_count INTEGER CHECK (pan_count IS NULL OR (pan_count BETWEEN 1 AND 64)),
  source_url TEXT NOT NULL,
  checked_at TEXT,
  confidence TEXT NOT NULL CHECK (confidence IN
    ('official_page', 'official_page_unchecked', 'third_party', 'unconfirmed')),
  note TEXT
)''',
    '''
CREATE TABLE IF NOT EXISTS product_shade_pans (
  pan_key TEXT PRIMARY KEY,
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  position INTEGER NOT NULL CHECK (position >= 1),
  name TEXT,
  name_source TEXT,
  finish TEXT CHECK (finish IS NULL OR finish IN
    ('matte', 'satin', 'gloss', 'shimmer')),
  finish_source TEXT,
  colour INTEGER CHECK (colour IS NULL OR
    (colour >= 4278190080 AND colour <= 4294967295)),
  colour_source TEXT,
  colour_status TEXT NOT NULL DEFAULT 'missing' CHECK (colour_status IN
    ('manufacturer', 'swatch_sampled', 'legacy_estimate', 'measured_swatch',
     'missing')),
  measurement_ref TEXT,
  UNIQUE (product_id, position),
  CHECK ((colour IS NULL) = (colour_status = 'missing')),
  CHECK (colour IS NULL OR colour_source IS NOT NULL),
  CHECK (colour_status <> 'measured_swatch' OR measurement_ref IS NOT NULL)
)''',
    'CREATE INDEX IF NOT EXISTS idx_pans_product ON product_shade_pans(product_id)',
  ];

  /// Schema version 15: the shade data of the virtual try-on. One row per
  /// PRODUCT (every shade is a product of its own, with its own id, price, cart
  /// line and favourite). `colour` is NULL when the colour is not known; a
  /// colour always comes with its source and status (see `TryOnSeed`).
  static const _schemaV15 = [
    '''
CREATE TABLE IF NOT EXISTS product_shades (
  product_id INTEGER PRIMARY KEY REFERENCES products(id) ON DELETE CASCADE,
  kind TEXT NOT NULL,
  line_key TEXT,
  shade_code TEXT,
  shade_name TEXT,
  colour INTEGER,
  colour_source TEXT,
  colour_status TEXT NOT NULL DEFAULT 'missing',
  finish TEXT,
  finish_source TEXT,
  note TEXT
)''',
  ];

  /// Schema version 14: store categories the normalizer could not place with
  /// certainty wait here for a human (the admin panel reads this queue).
  static const _schemaV14 = [
    '''
CREATE TABLE IF NOT EXISTS category_review_queue (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  store TEXT NOT NULL DEFAULT '',
  raw_category TEXT NOT NULL,
  normalized_key TEXT NOT NULL,
  product_name TEXT NOT NULL DEFAULT '',
  reason TEXT NOT NULL,
  candidates TEXT NOT NULL DEFAULT '',
  ai_hint TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT 'pending',
  resolved_type TEXT,
  created_at INTEGER NOT NULL,
  resolved_at INTEGER,
  UNIQUE (store, normalized_key)
)''',
  ];

  /// Schema version 6: the user's cosmetic bag, the morning / evening care
  /// plan with its history and the change history of reaction diary entries.
  static const _schemaV6 = [
    '''
CREATE TABLE my_products (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  product_id INTEGER REFERENCES products(id) ON DELETE SET NULL,
  name TEXT NOT NULL,
  brand TEXT NOT NULL DEFAULT '',
  category TEXT NOT NULL DEFAULT '',
  purchased_at INTEGER,
  opened_at INTEGER,
  pao_months INTEGER,
  expires_at INTEGER,
  notes TEXT NOT NULL DEFAULT '',
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)''',
    '''
CREATE TABLE care_steps (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  period TEXT NOT NULL,
  position INTEGER NOT NULL,
  my_product_id INTEGER NOT NULL REFERENCES my_products(id) ON DELETE CASCADE,
  created_at INTEGER NOT NULL,
  UNIQUE (user_id, period, my_product_id)
)''',
    '''
CREATE TABLE care_logs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  day TEXT NOT NULL,
  period TEXT NOT NULL,
  my_product_id INTEGER REFERENCES my_products(id) ON DELETE SET NULL,
  product_name TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  UNIQUE (user_id, day, period, my_product_id)
)''',
    '''
CREATE TABLE reaction_history (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  reaction_id INTEGER NOT NULL REFERENCES reactions(id) ON DELETE CASCADE,
  changed_at INTEGER NOT NULL,
  summary TEXT NOT NULL
)''',
  ];

  /// Tables added in schema version 4: what each product is suitable for.
  /// `source` is 'seed' (curated) or 'ai' (validated AI classification).
  static const _schemaV4 = [
    '''
CREATE TABLE product_skin_types (
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  skin_type TEXT NOT NULL,
  source TEXT NOT NULL DEFAULT 'seed',
  PRIMARY KEY (product_id, skin_type, source)
)''',
    '''
CREATE TABLE product_color_types (
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  color_type TEXT NOT NULL,
  source TEXT NOT NULL DEFAULT 'seed',
  PRIMARY KEY (product_id, color_type, source)
)''',
    '''
CREATE TABLE product_undertones (
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  undertone TEXT NOT NULL,
  source TEXT NOT NULL DEFAULT 'seed',
  PRIMARY KEY (product_id, undertone, source)
)''',
    '''
CREATE TABLE product_concerns (
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  concern TEXT NOT NULL,
  source TEXT NOT NULL DEFAULT 'seed',
  PRIMARY KEY (product_id, concern, source)
)''',
    '''
CREATE TABLE product_tags (
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  tag TEXT NOT NULL,
  source TEXT NOT NULL DEFAULT 'seed',
  PRIMARY KEY (product_id, tag, source)
)''',
    '''
CREATE TABLE product_ai_classification (
  product_id INTEGER PRIMARY KEY REFERENCES products(id) ON DELETE CASCADE,
  model TEXT NOT NULL,
  confidence REAL NOT NULL,
  explanation TEXT NOT NULL DEFAULT '',
  created_at INTEGER NOT NULL
)''',
  ];

  /// The original tables (schema version 3).
  @visibleForTesting
  static List<String> get schemaV3 => _schema;

  static const _schema = [
    '''
CREATE TABLE users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  first_name TEXT NOT NULL,
  last_name TEXT NOT NULL DEFAULT '',
  email TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  phone TEXT NOT NULL DEFAULT '',
  city TEXT NOT NULL DEFAULT '',
  skin_type TEXT NOT NULL DEFAULT 'Нормальная',
  skin_tone TEXT NOT NULL DEFAULT 'Светлый',
  undertone TEXT NOT NULL DEFAULT 'Нейтральный',
  color_type TEXT NOT NULL DEFAULT '',
  skin_concerns TEXT NOT NULL DEFAULT '',
  bonus_points INTEGER NOT NULL DEFAULT 0,
  visits INTEGER NOT NULL DEFAULT 0,
  avatar_color INTEGER NOT NULL DEFAULT 4291535020,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)''',
    '''
CREATE TABLE settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
)''',
    '''
CREATE TABLE stores (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  distance_m INTEGER NOT NULL,
  address TEXT NOT NULL,
  rating REAL NOT NULL
)''',
    '''
CREATE TABLE products (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  brand TEXT NOT NULL,
  name TEXT NOT NULL,
  category TEXT NOT NULL,
  zone TEXT NOT NULL DEFAULT '',
  price INTEGER NOT NULL,
  old_price INTEGER,
  in_stock INTEGER NOT NULL DEFAULT 1,
  art TEXT NOT NULL DEFAULT 'bottle',
  color INTEGER NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  natural_percent INTEGER NOT NULL DEFAULT 80,
  featured INTEGER NOT NULL DEFAULT 0,
  trending INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL
)''',
    '''
CREATE TABLE product_prices (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  store_id INTEGER NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
  price INTEGER NOT NULL,
  in_stock INTEGER NOT NULL DEFAULT 1,
  UNIQUE (product_id, store_id)
)''',
    '''
CREATE TABLE favorites (
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  created_at INTEGER NOT NULL,
  PRIMARY KEY (user_id, product_id)
)''',
    '''
CREATE TABLE cart_items (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  store_id INTEGER REFERENCES stores(id) ON DELETE SET NULL,
  quantity INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL,
  UNIQUE (user_id, product_id)
)''',
    '''
CREATE TABLE orders (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  total INTEGER NOT NULL,
  bonus INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'Оформлен',
  created_at INTEGER NOT NULL
)''',
    '''
CREATE TABLE order_items (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  order_id INTEGER NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
  product_id INTEGER NOT NULL REFERENCES products(id),
  store_id INTEGER,
  quantity INTEGER NOT NULL,
  price INTEGER NOT NULL
)''',
    '''
CREATE TABLE reviews (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  user_id INTEGER REFERENCES users(id) ON DELETE SET NULL,
  author TEXT NOT NULL,
  rating INTEGER NOT NULL,
  body TEXT NOT NULL,
  photo_path TEXT,
  created_at INTEGER NOT NULL
)''',
    '''
CREATE TABLE search_history (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  query TEXT NOT NULL,
  created_at INTEGER NOT NULL,
  UNIQUE (user_id, query)
)''',
    '''
CREATE TABLE ingredients (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  risk INTEGER NOT NULL DEFAULT 0,
  is_allergen INTEGER NOT NULL DEFAULT 0,
  group_key TEXT
)''',
    '''
CREATE TABLE product_ingredients (
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  ingredient_id INTEGER NOT NULL REFERENCES ingredients(id) ON DELETE CASCADE,
  PRIMARY KEY (product_id, ingredient_id)
)''',
    '''
CREATE TABLE blacklist (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  group_key TEXT,
  enabled INTEGER NOT NULL DEFAULT 0,
  is_custom INTEGER NOT NULL DEFAULT 0
)''',
    '''
CREATE TABLE reactions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  product_id INTEGER NOT NULL REFERENCES products(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  severity INTEGER NOT NULL,
  reaction_date INTEGER NOT NULL,
  notes TEXT NOT NULL DEFAULT '',
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)''',
    '''
CREATE TABLE chat_messages (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  is_user INTEGER NOT NULL,
  text TEXT NOT NULL,
  created_at INTEGER NOT NULL
)''',
  ];
}
