import 'package:flutter_test/flutter_test.dart';
import 'package:mycelia_mobile_prototype/data/data_bundle.dart';

void main() {
  test('bundle round-trips with deterministic entity ordering', () {
    final bundle = LocalDataBundle(
      group: const LocalGroup(id: 'group-1', name: 'Field Notes'),
      exportedAt: DateTime.utc(2026, 11, 12),
      places: const [
        LocalPlace(
            id: 'place-b',
            groupId: 'group-1',
            name: 'B',
            latitude: 1,
            longitude: 2,
            sourceType: PlaceSourceType.tap),
        LocalPlace(
            id: 'place-a',
            groupId: 'group-1',
            name: 'A',
            latitude: 3,
            longitude: 4,
            sourceType: PlaceSourceType.gps),
      ],
      taxonomyNodes: const [
        LocalTaxonomyNode(
          id: 'node-1',
          groupId: 'group-1',
          name: 'Mushrooms',
          normalizedName: 'mushrooms',
          category: TaxonomyCategory.species,
          iconKey: 'species-default',
        ),
      ],
      placeTaxonomyTags: const [
        LocalPlaceTaxonomyTag(placeId: 'place-a', taxonomyNodeId: 'node-1')
      ],
      savedFilters: const [
        LocalSavedFilter(
            id: 'filter-1',
            groupId: 'group-1',
            name: 'Mushrooms',
            includeNodeIds: ['node-1'])
      ],
      systemFacetValues: const [
        LocalSystemFacetValue(
            placeId: 'place-a',
            facetKey: 'temperature_c',
            value: 12.5,
            source: 'device')
      ],
      trails: const [
        LocalTrail(id: 'trail-1', groupId: 'group-1', name: 'Loop')
      ],
      trailWaypoints: const [
        LocalTrailWaypoint(trailId: 'trail-1', sequence: 1, placeId: 'place-a')
      ],
      preferences: const {'notificationsEnabled': true},
    );

    final encoded = bundle.encode();
    final decoded = LocalDataBundle.decode(encoded);

    expect(decoded.places.map((place) => place.id), ['place-a', 'place-b']);
    expect(decoded.taxonomyNodes.single.category, TaxonomyCategory.species);
    expect(decoded.systemFacetValues.single.value, 12.5);
    expect(decoded.trailWaypoints.single.placeId, 'place-a');
    expect(decoded.encode(), encoded);
  });

  test('bundle validation rejects out-of-range coordinates', () {
    final bundle = LocalDataBundle(
      group: const LocalGroup(id: 'group-1', name: 'Field Notes'),
      exportedAt: DateTime.utc(2026, 11, 12),
      places: const [
        LocalPlace(
            id: 'place-1',
            groupId: 'group-1',
            name: 'Invalid',
            latitude: 91,
            longitude: 0,
            sourceType: PlaceSourceType.tap)
      ],
    );

    expect(bundle.validate, throwsFormatException);
  });

  test('decode rejects unsupported schema versions', () {
    expect(
      () => LocalDataBundle.decode('{"schemaVersion":99}'),
      throwsA(isA<FormatException>().having(
          (error) => error.message, 'message', contains('Unsupported'))),
    );
  });
}
