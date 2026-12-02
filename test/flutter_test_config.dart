import 'dart:async';
import 'dart:io';

import 'package:sqflite/utils/utils.dart' as sqflite_utils;

import 'package:cosmetix/database/catalog_data.dart';
import 'package:cosmetix/database/database_helper.dart';

import 'support/verified_offers.dart';

/// Runs before every test file. The catalog JSON is read straight from the
/// project folder: that needs no Flutter binding (a binding would block the
/// real HTTP the AI tests use) and no async I/O inside widget tests.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  CatalogData.assetReader = (path) async => File(path).readAsStringSync();
  // the old tests expect shop prices: give them verified fixture offers
  // (the new honesty tests switch this off)
  DatabaseHelper.afterSeed = verifyDemoOffers;
  // sqflite starts a 10 s "the database lock is held for long" WARNING timer
  // whenever a query has to queue behind another one. In a widget test that
  // timer lives in the fake clock: when a background catalog query is still
  // queued at the end of a test (more likely on a loaded machine), the test
  // fails with "A Timer is still pending" although nothing is wrong. The
  // warning is a debugging aid only, so it is switched off for the tests.
  // ignore: deprecated_member_use
  sqflite_utils.lockWarningDuration = null;
  await testMain();
}
