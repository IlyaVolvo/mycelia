import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../core/models.dart';

const _schema = '''
CREATE TABLE categories (id TEXT PRIMARY KEY, name TEXT NOT NULL, position INTEGER NOT NULL);
CREATE TABLE recorded_fields (field TEXT PRIMARY KEY);
CREATE TABLE tags (id TEXT PRIMARY KEY, name TEXT NOT NULL, category_id TEXT NOT NULL, parent_id TEXT);
CREATE TABLE tag_best_conditions (tag_id TEXT NOT NULL, field TEXT NOT NULL, spec TEXT NOT NULL, PRIMARY KEY (tag_id, field));
CREATE TABLE places (
  id TEXT PRIMARY KEY, name TEXT NOT NULL, label TEXT NOT NULL, notes TEXT NOT NULL,
  latitude REAL NOT NULL CHECK (latitude BETWEEN -90 AND 90),
  longitude REAL NOT NULL CHECK (longitude BETWEEN -180 AND 180),
  terrain TEXT, altitude REAL, accuracy REAL, source TEXT NOT NULL, photo TEXT,
  alerts_muted INTEGER NOT NULL, created_at TEXT NOT NULL);
CREATE TABLE place_tags (place_id TEXT NOT NULL REFERENCES places(id) ON DELETE CASCADE, tag_id TEXT NOT NULL, PRIMARY KEY (place_id, tag_id));
CREATE TABLE visits (
  id TEXT PRIMARY KEY, place_id TEXT NOT NULL REFERENCES places(id) ON DELETE CASCADE,
  date TEXT NOT NULL, date_precision TEXT NOT NULL, has_time INTEGER NOT NULL, notes TEXT NOT NULL,
  needs_details INTEGER NOT NULL, exploration_id TEXT, conditions_source TEXT NOT NULL);
CREATE INDEX visits_place ON visits(place_id);
CREATE TABLE visit_conditions (visit_id TEXT NOT NULL REFERENCES visits(id) ON DELETE CASCADE, field TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY (visit_id, field));
CREATE TABLE visit_amounts (visit_id TEXT NOT NULL REFERENCES visits(id) ON DELETE CASCADE, tag_id TEXT NOT NULL, amount INTEGER NOT NULL, PRIMARY KEY (visit_id, tag_id));
CREATE TABLE visit_photos (visit_id TEXT NOT NULL REFERENCES visits(id) ON DELETE CASCADE, position INTEGER NOT NULL, file TEXT NOT NULL, PRIMARY KEY (visit_id, position));
CREATE TABLE alert_rules (id TEXT PRIMARY KEY, name TEXT NOT NULL, radius REAL NOT NULL, enabled INTEGER NOT NULL, tags TEXT NOT NULL);
CREATE TABLE saved_filters (id TEXT PRIMARY KEY, name TEXT NOT NULL, spec TEXT NOT NULL);
CREATE TABLE goals (id TEXT PRIMARY KEY, name TEXT NOT NULL, tags TEXT NOT NULL, weights TEXT NOT NULL, notify INTEGER NOT NULL, min_level INTEGER NOT NULL, weekends_only INTEGER NOT NULL);
''';

/// One collection's own database file and photo folder.
class CollectionStore {
  CollectionStore(Directory root, String id) : folder = Directory(p.join(root.path, 'collections', id)) {
    photos.createSync(recursive: true);
    _db = sqlite3.open(p.join(folder.path, 'collection.db'));
    _db.execute('PRAGMA foreign_keys = ON');
    final version = _db.userVersion;
    if (version > 1) {
      _db.close();
      throw StateError('This collection was saved by a newer version of the app.');
    }
    if (version == 0) {
      _write(() {
        _db.execute(_schema);
        _db.userVersion = 1;
      });
    }
  }

  final Directory folder;
  Directory get photos => Directory(p.join(folder.path, 'photos'));
  late final Database _db;

  void _write(void Function() body) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      body();
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  void close() => _db.close();

  static List<String> _strings(Object? json) => (jsonDecode(json as String) as List).cast<String>();

  void loadInto(Collection c) {
    c.categories.addAll([for (final r in _db.select('SELECT * FROM categories ORDER BY position')) Category(id: r['id'], name: r['name'])]);
    final fields = {for (final f in RecordedField.values) f.name: f};
    c.fields.addAll([for (final r in _db.select('SELECT field FROM recorded_fields')) ?fields[r['field']]]);

    final best = <String, BestConditions>{};
    for (final r in _db.select('SELECT * FROM tag_best_conditions')) {
      _readBest(best[r['tag_id']] ??= BestConditions(), r['field'], jsonDecode(r['spec']));
    }
    c.tags.addAll([
      for (final r in _db.select('SELECT * FROM tags ORDER BY rowid'))
        Tag(id: r['id'], name: r['name'], categoryId: r['category_id'], parentId: r['parent_id'], best: best[r['id']])
    ]);

    final conditions = <String, Map<String, String>>{}, amounts = <String, Map<String, int>>{}, photos = <String, List<String>>{};
    for (final r in _db.select('SELECT * FROM visit_conditions')) {
      (conditions[r['visit_id']] ??= {})[r['field']] = r['value'];
    }
    for (final r in _db.select('SELECT * FROM visit_amounts ORDER BY rowid')) {
      (amounts[r['visit_id']] ??= {})[r['tag_id']] = r['amount'];
    }
    for (final r in _db.select('SELECT * FROM visit_photos ORDER BY position')) {
      (photos[r['visit_id']] ??= []).add(r['file']);
    }
    final visits = <String, List<Visit>>{};
    for (final r in _db.select('SELECT * FROM visits ORDER BY rowid')) {
      (visits[r['place_id']] ??= []).add(Visit(
          id: r['id'], date: DateTime.parse(r['date']), precision: DatePrecision.values.byName(r['date_precision']),
          hasTime: r['has_time'] == 1, notes: r['notes'], needsDetails: r['needs_details'] == 1, explorationId: r['exploration_id'],
          amounts: amounts[r['id']], photos: photos[r['id']],
          conditions: _readConditions(conditions[r['id']] ?? {}, ConditionSource.values.byName(r['conditions_source']))));
    }
    final tags = <String, Set<String>>{};
    for (final r in _db.select('SELECT * FROM place_tags ORDER BY rowid')) {
      (tags[r['place_id']] ??= {}).add(r['tag_id']);
    }
    c.places.addAll([
      for (final r in _db.select('SELECT * FROM places ORDER BY rowid'))
        Place(
            id: r['id'], name: r['name'], label: r['label'], notes: r['notes'], latitude: r['latitude'], longitude: r['longitude'],
            terrain: r['terrain'], altitude: r['altitude'], accuracy: r['accuracy'], source: r['source'], photo: r['photo'],
            muted: r['alerts_muted'] == 1, createdAt: DateTime.parse(r['created_at']), tags: tags[r['id']], visits: visits[r['id']])
    ]);
    c.rules.addAll([
      for (final r in _db.select('SELECT * FROM alert_rules ORDER BY rowid'))
        AlertRule(id: r['id'], name: r['name'], radius: r['radius'], enabled: r['enabled'] == 1, tags: _strings(r['tags']).toSet())
    ]);
    c.savedFilters.addAll([
      for (final r in _db.select('SELECT * FROM saved_filters ORDER BY rowid'))
        SavedFilter(id: r['id'], name: r['name'], filter: _readFilter(jsonDecode(r['spec'])))
    ]);
    final criteria = {for (final k in Criterion.values) k.name: k};
    c.goals.addAll([
      for (final r in _db.select('SELECT * FROM goals ORDER BY rowid'))
        Goal(
            id: r['id'], name: r['name'], tags: _strings(r['tags']).toSet(), notify: r['notify'] == 1, minLevel: r['min_level'],
            weekendsOnly: r['weekends_only'] == 1,
            weights: {for (final e in (jsonDecode(r['weights']) as Map<String, dynamic>).entries) if (criteria[e.key] != null) criteria[e.key]!: e.value as int})
    ]);
  }

  /// Everything except places: categories, tags, rules, filters and goals.
  void saveSetup(Collection c) => _write(() {
        for (final t in ['categories', 'recorded_fields', 'tags', 'tag_best_conditions', 'alert_rules', 'saved_filters', 'goals']) {
          _db.execute('DELETE FROM $t');
        }
        for (final (i, x) in c.categories.indexed) {
          _db.execute('INSERT INTO categories VALUES (?,?,?)', [x.id, x.name, i]);
        }
        for (final f in c.fields) {
          _db.execute('INSERT INTO recorded_fields VALUES (?)', [f.name]);
        }
        for (final t in c.tags) {
          _db.execute('INSERT INTO tags VALUES (?,?,?,?)', [t.id, t.name, t.categoryId, t.parentId]);
          if (t.best != null) {
            _bestRows(t.best!).forEach((field, spec) => _db.execute('INSERT INTO tag_best_conditions VALUES (?,?,?)', [t.id, field, jsonEncode(spec)]));
          }
        }
        for (final r in c.rules) {
          _db.execute('INSERT INTO alert_rules VALUES (?,?,?,?,?)', [r.id, r.name, r.radius, r.enabled ? 1 : 0, jsonEncode(r.tags.toList())]);
        }
        for (final f in c.savedFilters) {
          _db.execute('INSERT INTO saved_filters VALUES (?,?,?)', [f.id, f.name, jsonEncode(_filterMap(f.filter))]);
        }
        for (final g in c.goals) {
          _db.execute('INSERT INTO goals VALUES (?,?,?,?,?,?,?)', [
            g.id, g.name, jsonEncode(g.tags.toList()), jsonEncode({for (final e in g.weights.entries) e.key.name: e.value}),
            g.notify ? 1 : 0, g.minLevel, g.weekendsOnly ? 1 : 0
          ]);
        }
      });

  /// Saves places with their tags and visits, all or nothing.
  void savePlaces(Iterable<Place> places) => _write(() {
        for (final x in places) {
          _db.execute('DELETE FROM place_tags WHERE place_id = ?', [x.id]);
          _db.execute('DELETE FROM visits WHERE place_id = ?', [x.id]);
          // Updating keeps the place's position in the list.
          _db.execute('''INSERT INTO places VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)
            ON CONFLICT (id) DO UPDATE SET name = excluded.name, label = excluded.label, notes = excluded.notes,
              latitude = excluded.latitude, longitude = excluded.longitude, terrain = excluded.terrain, altitude = excluded.altitude,
              accuracy = excluded.accuracy, source = excluded.source, photo = excluded.photo, alerts_muted = excluded.alerts_muted''', [
            x.id, x.name, x.label, x.notes, x.latitude, x.longitude, x.terrain, x.altitude, x.accuracy, x.source, x.photo,
            x.muted ? 1 : 0, x.createdAt.toIso8601String()
          ]);
          for (final t in x.tags) {
            _db.execute('INSERT INTO place_tags VALUES (?,?)', [x.id, t]);
          }
          for (final v in x.visits) {
            _db.execute('INSERT INTO visits VALUES (?,?,?,?,?,?,?,?,?)', [
              v.id, x.id, v.date.toIso8601String(), v.precision.name, v.hasTime ? 1 : 0, v.notes, v.needsDetails ? 1 : 0, v.explorationId, v.conditions.source.name
            ]);
            conditionRows(v.conditions).forEach((f, value) => _db.execute('INSERT INTO visit_conditions VALUES (?,?,?)', [v.id, f, value]));
            v.amounts.forEach((t, n) => _db.execute('INSERT INTO visit_amounts VALUES (?,?,?)', [v.id, t, n]));
            for (final (i, f) in v.photos.indexed) {
              _db.execute('INSERT INTO visit_photos VALUES (?,?,?)', [v.id, i, f]);
            }
          }
        }
      });

  void deletePlace(String id) => _db.execute('DELETE FROM places WHERE id = ?', [id]);
}

Map<String, String> conditionRows(Conditions c) => {
      if (c.weather != null) 'weather': c.weather!,
      if (c.temperature != null) 'temperature': '${c.temperature}',
      if (c.rainMm != null) 'rain_mm': '${c.rainMm}' else if (c.rain != null) 'rain_level': '${c.rain}',
      for (final e in c.extra.entries) e.key: '${e.value}',
    };

Conditions _readConditions(Map<String, String> m, ConditionSource source) => Conditions(
      source: source, weather: m['weather'], temperature: double.tryParse(m['temperature'] ?? ''), rainMm: double.tryParse(m['rain_mm'] ?? ''),
      rain: int.tryParse(m['rain_level'] ?? ''),
      extra: {for (final e in m.entries) if (!const {'weather', 'temperature', 'rain_mm', 'rain_level'}.contains(e.key)) e.key: ?double.tryParse(e.value)});

Map<String, Object> _bestRows(BestConditions b) => {
      if (b.months.isNotEmpty) 'months': b.months.toList(),
      for (final e in b.ranges.entries) if (!e.value.isEmpty) e.key: {'low': e.value.low, 'high': e.value.high},
      if (b.afterRain) 'after_rain': true,
      if (b.weather.isNotEmpty) 'weather': b.weather.toList(),
      if (b.terrain.isNotEmpty) 'terrain': b.terrain.toList(),
    };

void _readBest(BestConditions b, String field, Object? spec) {
  switch (field) {
    case 'months':
      b.months.addAll((spec as List).cast<int>());
    case 'after_rain':
      b.afterRain = spec == true;
    case 'weather':
      b.weather.addAll((spec as List).cast<String>());
    case 'terrain':
      b.terrain.addAll((spec as List).cast<String>());
    default:
      final m = spec as Map<String, dynamic>;
      b.ranges[field] = Range((m['low'] as num?)?.toDouble(), (m['high'] as num?)?.toDouble());
  }
}

Map<String, Object?> _filterMap(PlaceFilter f) => {
      'tags': f.tags.toList(), 'dates': f.dates, 'weather': f.weather.toList(), 'temperature': f.temperature, 'terrain': f.terrain.toList()
    };
PlaceFilter _readFilter(Map<String, dynamic> m) => PlaceFilter(
    tags: (m['tags'] as List).cast<String>().toSet(), dates: m['dates'], weather: (m['weather'] as List).cast<String>().toSet(),
    temperature: m['temperature'], terrain: (m['terrain'] as List).cast<String>().toSet());

/// App-wide file: which collections exist, their order and which are active.
class AppFile {
  AppFile(this.root);
  final Directory root;
  File get _file => File(p.join(root.path, 'app.json'));

  Map<String, dynamic> read() => _file.existsSync() ? jsonDecode(_file.readAsStringSync()) as Map<String, dynamic> : {};

  /// Written beside the old file, then swapped, so a crash cannot leave half a file.
  void write(Map<String, Object?> data) {
    final next = File('${_file.path}.new')..writeAsStringSync(jsonEncode(data), flush: true);
    next.renameSync(_file.path);
  }
}
