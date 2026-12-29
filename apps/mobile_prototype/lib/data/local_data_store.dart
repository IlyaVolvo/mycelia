import "package:flutter/foundation.dart";
import "package:sembast/sembast_memory.dart";
import "package:sembast_web/sembast_web.dart";

import "data_bundle.dart";

class LocalDataStore {
  LocalDataStore(this._database);

  static const databaseName = "mycelia-local-data";
  static final StoreRef<String, String> _bundles =
      StoreRef<String, String>.main();

  final Database _database;

  static Future<LocalDataStore> openBrowser() async {
    if (!kIsWeb) {
      throw UnsupportedError(
          "IndexedDB storage is only available in a browser");
    }
    return LocalDataStore(await databaseFactoryWeb.openDatabase(databaseName));
  }

  static Future<LocalDataStore> open() async {
    if (!kIsWeb) {
      return openMemory();
    }

    try {
      return await openBrowser();
    } on Object {
      return openMemory();
    }
  }

  static Future<LocalDataStore> openMemory() async {
    return LocalDataStore(
        await newDatabaseFactoryMemory().openDatabase(databaseName));
  }

  Future<void> saveBundle(LocalDataBundle bundle) async {
    bundle.validate();
    await _bundles
        .record("bundle:${bundle.group.id}")
        .put(_database, bundle.encode());
  }

  Future<LocalDataBundle?> loadBundle(String groupId) async {
    final encoded = await _bundles.record("bundle:$groupId").get(_database);
    return encoded == null ? null : LocalDataBundle.decode(encoded);
  }

  Future<void> saveSnapshot(String key, String encoded) async {
    await _bundles.record("snapshot:$key").put(_database, encoded);
  }

  Future<String?> loadSnapshot(String key) =>
      _bundles.record("snapshot:$key").get(_database);

  Future<void> close() => _database.close();
}
