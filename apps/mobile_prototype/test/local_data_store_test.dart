import 'package:flutter_test/flutter_test.dart';
import 'package:mycelia_mobile_prototype/data/data_bundle.dart';
import 'package:mycelia_mobile_prototype/data/local_data_store.dart';
import 'package:mycelia_mobile_prototype/state/demo_state.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  test('stores and loads a validated bundle by group id', () async {
    final database = await newDatabaseFactoryMemory().openDatabase('test');
    final store = LocalDataStore(database);
    final bundle = LocalDataBundle(
      group: const LocalGroup(id: 'group-1', name: 'Field Notes'),
      exportedAt: DateTime.utc(2026, 11, 12),
      places: const [
        LocalPlace(
            id: 'place-1',
            groupId: 'group-1',
            name: 'Creek',
            latitude: 45,
            longitude: -122,
            sourceType: PlaceSourceType.gps),
      ],
    );

    await store.saveBundle(bundle);
    final loaded = await store.loadBundle('group-1');

    expect(loaded?.places.single.name, 'Creek');
    expect(await store.loadBundle('missing'), isNull);
    await store.close();
  });

  test('restores prototype state after a later state object hydrates',
      () async {
    final database =
        await newDatabaseFactoryMemory().openDatabase('state-test');
    final store = LocalDataStore(database);
    final original = DemoState();
    await original.hydrate(store);
    original.addTag(name: 'Saved locally');
    await original.flushPersistence();

    final restored = DemoState();
    await restored.hydrate(store);

    expect(restored.tags.map((tag) => tag.name), contains('Saved locally'));
    expect(restored.places.map((place) => place.id), contains('place-1'));
    expect(restored.taxonomyRoots.single.name, 'Mushrooms');
    await store.close();
  });
}
