import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mycelia/app_state.dart';
import 'package:mycelia/core/logic.dart';
import 'package:mycelia/core/models.dart';
import 'package:mycelia/data/transfer.dart';
import 'package:mycelia/services/native.dart';
import 'package:mycelia/services/weather.dart';

import 'support/sample.dart';

/// Enough turns for saved visits to get their weather.
Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  AppState reopen(Directory root) => AppState(root: root, native: FakeNative(), weather: FakeWeather(), clock: () => today);

  group('storage', () {
    test('everything survives a restart', () {
      final s = sampleApp(), c = s.app.collections.first;
      c.savedFilters.add(SavedFilter(id: 'f', name: 'F', filter: PlaceFilter(tags: {'gold'}, dates: '30', weather: {'Rain'}, temperature: 'cold', terrain: {'Meadow'})));
      c.goals.first.weekendsOnly = true;
      s.app.saveSetup(c);
      final v = seen('old', DateTime(2023), {'gold': 2}, Conditions(rain: 1, source: ConditionSource.user), 'From memory')..precision = DatePrecision.year;
      v.photos.addAll(['b.jpg', 'a.jpg']);
      c.place('ridge')!.visits.add(v);
      s.app.savePlace(c, c.place('ridge')!);
      s.app.dispose();

      final app = reopen(s.root), d = app.collections.first;
      expect(app.collections.map((x) => (x.name, x.active)), [('Mushrooms', true), ('Sightseeing', false)]);
      expect(toGeoJson(d), toGeoJson(c));
      expect(d.places.map((p) => p.id).toSet(), {'ridge', 'bench', 'mill', 'cedar'});
      final w = d.place('ridge')!.visits.firstWhere((x) => x.id == 'old');
      expect((w.precision, w.conditions.rain, w.conditions.rainMm, w.conditions.source), (DatePrecision.year, 1, null, ConditionSource.user));
      expect(w.photos, ['b.jpg', 'a.jpg']);
      expect(d.tag('chant')!.best!.ranges['humidity']!.low, 70);
      expect(d.tag('chant')!.best!.ranges['humidity']!.high, isNull);
      expect(d.savedFilters.single.filter.count, 5);
      expect(d.goals.single.weekendsOnly, isTrue);
      expect(d.goals.single.weights, c.goals.single.weights);
      expect(d.rules.map((r) => (r.name, r.radius, r.enabled)), [('Fall gold', 500, true), ('Morel spots', 1000, false)]);
    });

    test('a broken collection file is reported, kept, and leaves the others working', () {
      final s = sampleApp();
      final f = File('${s.app.store(s.app.collections.first).folder.path}/collection.db');
      s.app.dispose();
      f.writeAsStringSync('not a database at all, but long enough to be read as one ' * 40);
      final app = reopen(s.root);
      expect(app.unreadable, ['Mushrooms']);
      expect(app.collections.single.name, 'Sightseeing');
      app.setActive(app.collections.single, true);
      app.dispose();
      expect(reopen(s.root).unreadable, ['Mushrooms']);
      expect(f.existsSync(), isTrue);
    });

    test('collections are separate, and deleting one removes only its files', () {
      final s = sampleApp(), a = s.app.collections[0], b = s.app.collections[1], folder = s.app.store(a).folder;
      s.app.deleteCollection(a);
      expect(folder.existsSync(), isFalse);
      expect(s.app.store(b).folder.existsSync(), isTrue);
      s.app.deleteCollection(b);
      expect(s.app.collections, [b], reason: 'the last one stays');
    });

    test('deleting a tag updates places, visits, rules and goals', () {
      final s = sampleApp(), c = s.app.collections.first;
      s.app.deleteTag(c, c.tag('chant')!);
      expect(c.tag('gold')!.parentId, isNull);
      expect(c.place('bench')!.tags, {'fall'});
      expect(c.rules.first.tags, {'fall'});
      expect(c.goals.single.tags, isEmpty);
      expect(c.goals.single.notify, isFalse);
      s.app.deleteTag(c, c.tag('gold')!);
      s.app.dispose();
      final d = reopen(s.root).collections.first;
      expect(d.place('ridge')!.tags, {'fall'});
      expect(d.place('ridge')!.visits.every((v) => v.amounts.isEmpty), isTrue);
    });
  });

  group('visits', () {
    test('saved at once, then filled in; the tag found is added to the place', () async {
      final s = sampleApp(), c = s.app.collections.first, p = c.place('bench')!;
      s.app.saveVisit(c, p, s.app.newVisit(c)..amounts['morel'] = 1, quick: true);
      expect(p.visits.single.conditions.source, ConditionSource.waiting);
      expect(p.tags, contains('morel'));
      await settle();
      expect(p.visits.single.conditions.temperature, 12);
      expect(p.visits.single.needsDetails, isFalse);
    });

    test('without a signal it waits, also across a restart', () async {
      final s = sampleApp(), c = s.app.collections.first, p = c.place('bench')!;
      s.weather.offline = true;
      s.app.saveVisit(c, p, s.app.newVisit(c), quick: true);
      await settle();
      expect(missingDetails(c, p, p.visits.single), ['how much you found']);
      s.app.dispose();
      final app = reopen(s.root), v = app.collections.first.place('bench')!.visits.single;
      expect(v.conditions.source, ConditionSource.waiting);
      await app.retryWaiting();
      expect(app.collections.first.place('bench')!.visits.single.conditions.weather, 'Cloudy');
    });

    test('values entered by the user are never replaced', () async {
      final s = sampleApp(), c = s.app.collections.first, p = c.place('bench')!, v = s.app.newVisit(c);
      s.app.saveVisit(c, p, v);
      v.conditions = Conditions(weather: 'Fog', source: ConditionSource.user);
      await settle();
      expect(v.conditions.weather, 'Fog');
    });

    test('a collection that does not record weather never asks for it', () async {
      final s = sampleApp(both: true), c = s.app.collections[1];
      s.app.saveVisit(c, c.places.single, s.app.newVisit(c), quick: true);
      await settle();
      expect(s.weather.asked, 0);
      expect(c.places.single.visits.single.needsDetails, isFalse);
    });

    test('exploring survives a restart; shared weather skips edited visits', () async {
      final s = sampleApp(both: true), c = s.app.collections.first;
      s.app.startExploring();
      for (final id in ['ridge', 'bench']) {
        s.app.saveVisit(c, c.place(id)!, s.app.newVisit(c)..amounts['chant'] = 1, quick: true);
      }
      final sight = s.app.collections[1];
      s.app.saveVisit(sight, sight.places.single, s.app.newVisit(sight), quick: true);
      await settle();
      s.app.dispose();
      final app = reopen(s.root);
      expect(app.explored.length, 3);
      app.explored.firstWhere((r) => r.place.id == 'bench').visit.conditions = Conditions(weather: 'Snow', source: ConditionSource.user);
      app.finishExploring(shared: Conditions(weather: 'Rain', temperature: 9, source: ConditionSource.user));
      Visit last(int k, String id) => app.collections[k].place(id)!.newestVisits.first;
      expect((last(0, 'ridge').conditions.weather, last(0, 'bench').conditions.weather, last(1, 'cedarfalls').conditions.isEmpty), ('Rain', 'Snow', true));
      expect(app.explorationId, isNull);
    });

    test('photos follow their visit, and cancelled ones are cleaned up', () async {
      final s = sampleApp(), c = s.app.collections.first, p = c.place('bench')!;
      final src = File('${s.root.path}/x.JPG')..writeAsStringSync('photo');
      final kept = await s.app.addPhoto(c, src.path), cancelled = await s.app.addPhoto(c, src.path);
      final v = s.app.newVisit(c)..photos.add(kept);
      s.app.saveVisit(c, p, v);
      s.app.dispose();
      final app = reopen(s.root), d = app.collections.first;
      expect((app.photoFile(d, kept).existsSync(), app.photoFile(d, cancelled).existsSync()), (true, false));
      app.deleteVisit(d, d.place('bench')!, d.place('bench')!.visits.single);
      expect(app.photoFile(d, kept).existsSync(), isFalse);
      expect(src.existsSync(), isTrue);
    });
  });

  group('alerts and notifications', () {
    test('the background list follows every change', () async {
      final s = sampleApp(), c = s.app.collections.first;
      Set<Object?> ids() => {for (final t in s.native.targets) t['id']};
      expect(ids(), {'mush|ridge', 'mush|bench'});
      s.app.setActive(s.app.collections[1], true);
      expect(ids(), {'mush|ridge', 'mush|bench', 'sights|cedarfalls'});
      s.app.savePlace(c, c.place('ridge')!..muted = true);
      s.app.setActive(s.app.collections[1], false);
      expect(ids(), {'mush|bench'});
      s.app.deletePlace(c, c.place('bench')!);
      expect(ids(), isEmpty);
    });

    test('good days are announced the evening before, from a fresh forecast only', () async {
      final s = sampleApp();
      await s.app.start((_) {});
      await settle();
      expect(s.app.here, isNotNull);
      expect([for (final d in s.native.days) (d['id'], DateTime.fromMillisecondsSinceEpoch(((d['at']! as double) * 1000).round()))], [
        ('day|mush|g1|2026-10-19', DateTime(2026, 10, 18, 18)),
        ('day|mush|g1|2026-10-20', DateTime(2026, 10, 19, 18)),
      ]);
      expect(s.native.days.first['body'], contains('Best: Old Mill Track'));
      s.app.collections.first.goals.single.notify = false;
      s.app.saveSetup(s.app.collections.first);
      expect(s.native.days, isEmpty);
    });

    test('nearby lists matches in range, nearest first', () async {
      final s = sampleApp(both: true);
      await s.app.start((_) {});
      await settle();
      expect(s.app.nearby.map((t) => t.place.id), ['ridge', 'bench', 'cedarfalls']);
    });
  });

  group('import and export', () {
    for (final csv in [false, true]) {
      test('${csv ? 'CSV' : 'GeoJSON'} brings back the same places', () {
        final a = mushrooms();
        a.place('ridge')!.notes = 'Two lines,\nwith a "quote"';
        a.place('bench')!.name = '=1+1';
        a.place('mill')!.visits.add(Visit(id: 'y', date: DateTime(2023), precision: DatePrecision.year, hasTime: false));
        final text = csv ? toCsv(a) : toGeoJson(a), b = Collection(id: 'b', name: 'b', fields: {...RecordedField.values});
        final preview = readImport(b, csv ? 'x.csv' : 'x.geojson', text);
        expect(preview.problems, isEmpty);
        applyImport(b, preview, keepDuplicates: false);
        expect(csv ? toCsv(b) : toGeoJson(b), text);
        expect(b.path(b.tags.firstWhere((t) => t.name == 'Golden chanterelle').id), 'Chanterelle › Golden chanterelle');
        expect(readImport(b, csv ? 'x.csv' : 'x.geojson', text).places.every((p) => p.duplicateOf != null), isTrue);
      });
    }

    test('a spreadsheet never gets a live formula', () => expect(toCsv(mushrooms()..place('bench')!.name = '=1+1'), contains("'=1+1")));

    test('bad rows are listed and the rest is kept', () {
      final p = readImport(mushrooms(), 'a.csv', 'Title,Lat,Lng,tags\nGood,45,-90,Oyster; Fall\n,45,-90,\nFar,95,-90,\nText,abc,-90,\n');
      expect(p.places.single.name, 'Good');
      expect(p.problems.length, 3);
      final c = mushrooms(), added = applyImport(c, p, keepDuplicates: false).single;
      expect(added.tags.map((t) => c.path(t)).toSet(), {'Oyster', 'Fall'});
      expect(added.tags, contains('fall'));
    });

    test('files that are something else are refused', () {
      expect(() => readImport(mushrooms(), 'a.json', '{"a":1}'), throwsFormatException);
      expect(() => readImport(mushrooms(), 'a.json', 'hello'), throwsFormatException);
      expect(() => readImport(mushrooms(), 'a.csv', 'a,b\n1,2'), throwsFormatException);
    });
  });

  group('weather service', () {
    Map<String, dynamic> hours(DateTime from, int days) {
      final t = [for (var i = 0; i < days * 24; i++) from.add(Duration(hours: i))];
      return {
        'hourly': {
          'time': [for (final x in t) x.toIso8601String().substring(0, 16)],
          'temperature_2m': [for (final x in t) x.hour.toDouble()],
          'relative_humidity_2m': [for (final _ in t) 80],
          'visibility': [for (final _ in t) 24000],
          'wind_speed_10m': [for (final _ in t) 7.6],
          'weather_code': [for (final x in t) x.hour == 10 || x.hour == 11 ? 61 : 3],
          'precipitation': [for (final _ in t) .25],
        }
      };
    }

    test('sends only a rounded area, and reads the right hour', () async {
      late Uri asked;
      final w = OpenMeteo(clock: () => today, client: MockClient((r) async {
        asked = r.url;
        return http.Response(jsonEncode(hours(DateTime(2026, 10, 7), 5)), 200);
      }));
      final c = (await w.at(45.123456, -90.987654, DateTime(2026, 10, 11, 8, 40), hasTime: true))!;
      expect((asked.host, asked.queryParameters['latitude'], asked.queryParameters['longitude']), ('api.open-meteo.com', '45.1', '-91.0'));
      expect((asked.queryParameters['start_date'], asked.queryParameters['end_date']), ('2026-10-07', '2026-10-11'));
      expect((c.temperature, c.weather, c.rainMm), (9.0, 'Cloudy', 18.0));
      expect(c.extra, {'humidity': 80, 'visibility': 24, 'wind': 8});
      final whole = (await w.at(45, -90, DateTime(2026, 10, 11), hasTime: false))!;
      expect((whole.temperature, whole.weather), (13.0, 'Rain'));
    });

    test('older days use the archive, which has no visibility', () async {
      late Uri asked;
      final w = OpenMeteo(clock: () => today, client: MockClient((r) async {
        asked = r.url;
        final h = jsonDecode(jsonEncode(hours(DateTime(2023, 10, 8), 5))) as Map<String, dynamic>;
        (h['hourly'] as Map)['visibility'] = <double?>[for (var i = 0; i < 120; i++) null];
        return http.Response(jsonEncode(h), 200);
      }));
      final c = (await w.at(45, -90, DateTime(2023, 10, 12, 10), hasTime: true))!;
      expect(asked.host, 'archive-api.open-meteo.com');
      expect((c.extra.containsKey('visibility'), c.weather), (false, 'Rain'));
    });

    test('a refusal or an empty answer is not a value', () async {
      expect(OpenMeteo(client: MockClient((_) async => http.Response('busy', 429))).forecast(45, -90), throwsA(anything));
      final none = OpenMeteo(clock: () => today, client: MockClient((_) async => http.Response(jsonEncode({'hourly': {'time': <String>[], 'temperature_2m': <double>[]}}), 200)));
      expect(await none.at(45, -90, today, hasTime: true), isNull);
      expect(await none.at(45, -90, today.add(const Duration(days: 9)), hasTime: true), isNull);
    });
  });

  test('native calls without a phone do nothing', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    expect((await Native().status()).$1, LocationAccess.off);
  });
}
