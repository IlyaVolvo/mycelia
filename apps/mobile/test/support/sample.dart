import 'dart:io';

import 'package:mycelia/app_state.dart';
import 'package:mycelia/core/logic.dart';
import 'package:mycelia/core/models.dart';
import 'package:mycelia/services/native.dart';
import 'package:mycelia/services/weather.dart';

final today = DateTime(2026, 10, 18, 9, 41);

Conditions wx(String w, double t, double rain, {double humidity = 80, double visibility = 10, double wind = 8}) =>
    Conditions(weather: w, temperature: t, rainMm: rain, extra: {'humidity': humidity, 'visibility': visibility, 'wind': wind}, source: ConditionSource.service);

DayConditions day(int d, String w, double t, double rain, {double humidity = 80}) =>
    DayConditions(month: 10, date: DateTime(2026, 10, d), conditions: wx(w, t, rain, humidity: humidity));

final week = [
  day(18, 'Cloudy', 12, 14, humidity: 84), day(19, 'Cloudy', 13, 14, humidity: 82), day(20, 'Sunny', 14, 9, humidity: 72), day(21, 'Sunny', 16, 0, humidity: 55),
  day(22, 'Cloudy', 15, 0, humidity: 71), day(23, 'Rain', 11, 12, humidity: 93), day(24, 'Cloudy', 10, 18, humidity: 86),
];

class FakeWeather implements WeatherSource {
  bool offline = false;
  int asked = 0;
  @override
  Future<List<DayConditions>> forecast(double lat, double lon) async => offline ? throw const SocketException('offline') : week;
  @override
  Future<Conditions?> at(double lat, double lon, DateTime when, {required bool hasTime}) async {
    asked++;
    if (offline) throw const SocketException('offline');
    return when.year < 1950 ? null : wx('Cloudy', 12, 14, humidity: 84);
  }
}

class FakeNative extends Native {
  LocationAccess access = LocationAccess.always;
  bool notify = true;
  List<Map<String, Object>> targets = [], days = [];
  Position position = const Position(45, -90, altitude: 385, accuracy: 9);
  @override
  Future<(LocationAccess, bool)> status() async => (access, notify);
  @override
  Future<LocationAccess> requestWhileUsing() async => access = LocationAccess.whileUsing;
  @override
  Future<LocationAccess> requestAlways() async => access = LocationAccess.always;
  @override
  Future<bool> requestNotifications() async => notify = true;
  @override
  Future<void> openSettings() async {}
  @override
  Future<void> setTargets(List<Map<String, Object>> t) async => targets = t;
  @override
  Future<void> scheduleDays(List<Map<String, Object>> d) async => days = d;
  @override
  Stream<Position> positions() => Stream.value(position);
  @override
  Future<void> onOpen(void Function(String id) open) async => opened = open;
  void Function(String id)? opened;
}

/// Metres east and north of the test position.
Place spot(String id, String name, double east, double north, Set<String> tags, {String notes = '', String label = '', String? terrain, List<Visit>? visits}) => Place(
    id: id, name: name, latitude: 45 + north / 111195, longitude: -90 + east / 78627, tags: tags, notes: notes, label: label, terrain: terrain, visits: visits, createdAt: DateTime(2026, 1, 1));

Visit seen(String id, DateTime d, Map<String, int> amounts, [Conditions? c, String notes = '']) => Visit(id: id, date: d, amounts: amounts, conditions: c, notes: notes);

Collection mushrooms({bool active = true}) => Collection(
      id: 'mush', name: 'Mushrooms', icon: 'mushroom', color: 0xFF0D5C63, active: active, fields: {...RecordedField.values},
      categories: [Category(id: 'species', name: 'Species'), Category(id: 'season', name: 'Season')],
      tags: [
        Tag(id: 'chant', name: 'Chanterelle', categoryId: 'species', best: BestConditions(months: {8, 9, 10, 11}, ranges: {'temperature': const Range(8, 15), 'humidity': const Range(70, null)}, afterRain: true, terrain: {'Conifer forest'})),
        Tag(id: 'gold', name: 'Golden chanterelle', categoryId: 'species', parentId: 'chant'),
        Tag(id: 'pacific', name: 'Pacific golden', categoryId: 'species', parentId: 'gold'),
        Tag(id: 'morel', name: 'Morel', categoryId: 'species', best: BestConditions(months: {4, 5}, ranges: {'temperature': const Range(10, 20)})),
        Tag(id: 'fall', name: 'Fall', categoryId: 'season'),
        Tag(id: 'spring', name: 'Spring', categoryId: 'season'),
      ],
      places: [
        spot('ridge', 'Chanterelle Ridge', 210, 280, {'gold', 'fall'}, notes: 'Along the north side of the ridge, under the hemlocks.', label: 'Big patch, north side', terrain: 'Conifer forest', visits: [
          seen('v1', DateTime(2026, 10, 11, 8, 40), {'gold': 2}, wx('Rain', 11, 19)),
          seen('v2', DateTime(2025, 10, 12, 10), {'gold': 1}, wx('Cloudy', 12, 11)),
          seen('v3', DateTime(2026, 7, 19, 11), {'gold': 0}, wx('Sunny', 24, 0, humidity: 48), 'Too dry.'),
        ]),
        spot('bench', 'Hemlock Bench', -390, 150, {'chant', 'fall'}, terrain: 'Conifer forest'),
        spot('mill', 'Old Mill Track', -1200, -1400, {'gold'}, terrain: 'Conifer forest', visits: [seen('v4', DateTime(2025, 10, 19, 15), {'gold': 2}, wx('Cloudy', 10, 22))]),
        spot('cedar', 'Cedar Grove', 1500, 1500, {'morel', 'spring'}, terrain: 'Mixed forest', visits: [seen('v5', DateTime(2026, 5, 2, 10), {'morel': 2}, wx('Sunny', 14, 6))]),
      ],
      rules: [AlertRule(id: 'r1', name: 'Fall gold', tags: {'chant', 'fall'}), AlertRule(id: 'r2', name: 'Morel spots', tags: {'morel'}, radius: 1000, enabled: false)],
      goals: [Goal(id: 'g1', name: 'Find chanterelles', tags: {'chant'}, weights: {Criterion.conditions: 3, Criterion.past: 2, Criterion.terrain: 1, Criterion.rested: 1, Criterion.near: 1}, notify: true)],
    );

Collection sights({bool active = false}) => Collection(
      id: 'sights', name: 'Sightseeing', icon: 'sight', color: 0xFF7A3B5E, active: active,
      categories: [Category(id: 'type', name: 'Type'), Category(id: 'plan', name: 'Plan')],
      tags: [Tag(id: 'falls', name: 'Waterfall', categoryId: 'type', best: BestConditions(afterRain: true)), Tag(id: 'want', name: 'Want to go', categoryId: 'plan')],
      places: [spot('cedarfalls', 'Cedar Falls', -560, -310, {'falls', 'want'})],
      rules: [AlertRule(id: 's1', name: 'Want to go', tags: {'want'}, radius: 1000)],
      goals: [Goal(id: 'sg', name: 'New places to see', tags: {'want'}, weights: {Criterion.untried: 3, Criterion.conditions: 2, Criterion.near: 1})],
    );

({AppState app, FakeNative native, FakeWeather weather, Directory root}) sampleApp({bool empty = false, bool both = false, DateTime? at}) {
  final root = Directory.systemTemp.createTempSync('mycelia_test'), native = FakeNative(), weather = FakeWeather();
  final app = AppState(root: root, native: native, weather: weather, clock: () => at ?? today);
  if (!empty) {
    for (final c in [mushrooms(), sights(active: both)]) {
      app.addCollection(c);
      app.store(c).savePlaces(c.places);
    }
  }
  return (app: app, native: native, weather: weather, root: root);
}
