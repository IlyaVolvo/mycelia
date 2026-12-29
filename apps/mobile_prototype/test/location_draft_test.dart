import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mycelia_mobile_prototype/state/demo_state.dart';

void main() {
  test('place drafts require a name and a selected location before saving', () {
    final state = DemoState();
    state.beginPlaceDraft(sourceType: 'tap');
    state.setDraftName('  Forest find  ');

    expect(state.savePlaceDraft(), isNull);
    expect(state.places, hasLength(3));

    state.setDraftLocation(
        latitude: 45.2, longitude: -122.3, sourceType: 'tap');
    final place = state.savePlaceDraft();

    expect(place?.name, 'Forest find');
    expect(place?.latitude, 45.2);
    expect(place?.longitude, -122.3);
    expect(place?.sourceType, 'tap');
    expect(state.places.first, same(place));
  });

  test('photo metadata stays attached when a location is selected', () {
    final state = DemoState();
    final photoBytes = Uint8List.fromList([1, 2, 3]);
    state.beginPlaceDraft(sourceType: 'photo');
    state.attachDraftPhoto('local-photo.jpg', bytes: photoBytes);
    state.setDraftLocation(
        latitude: 45.4, longitude: -122.5, sourceType: 'photo');
    state.setDraftName('Photo find');

    final place = state.savePlaceDraft();

    expect(place?.sourceType, 'photo');
    expect(place?.photoPath, 'local-photo.jpg');
    expect(place?.photoBytes, same(photoBytes));
  });
}
