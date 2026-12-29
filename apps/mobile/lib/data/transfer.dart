import 'dart:convert';

import '../core/logic.dart';
import '../core/models.dart';
import 'collection_store.dart';

/// Import and export of places as GeoJSON or CSV. Photos are not included.

String _visitDate(Visit v) {
  final s = v.date.toIso8601String();
  return switch (v.precision) {
    DatePrecision.year => s.substring(0, 4),
    DatePrecision.month => s.substring(0, 7),
    DatePrecision.day => s.substring(0, v.hasTime ? 16 : 10),
  };
}

Visit? _readVisit(String text) {
  final t = text.trim();
  if (RegExp(r'^\d{4}$').hasMatch(t)) return Visit(id: newId(), date: DateTime(int.parse(t)), precision: DatePrecision.year, hasTime: false);
  if (RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(t)) {
    return Visit(id: newId(), date: DateTime(int.parse(t.substring(0, 4)), int.parse(t.substring(5))), precision: DatePrecision.month, hasTime: false);
  }
  final d = DateTime.tryParse(t);
  return d == null ? null : Visit(id: newId(), date: d.isUtc ? d.toLocal() : d, hasTime: t.length > 10);
}

List<String> _path(Collection c, String id) =>
    [c.categories.where((x) => x.id == c.tag(id)!.categoryId).firstOrNull?.name ?? '', ...c.lineage(id).reversed.map((t) => t.name)];

String toGeoJson(Collection c) => const JsonEncoder.withIndent('  ').convert({
      'type': 'FeatureCollection',
      'features': [
        for (final p in c.places)
          {
            'type': 'Feature',
            'geometry': {'type': 'Point', 'coordinates': [p.longitude, p.latitude, ?p.altitude]},
            'properties': {
              'name': p.name,
              if (p.label.isNotEmpty) 'label': p.label,
              if (p.notes.isNotEmpty) 'description': p.notes,
              'tags': [for (final t in p.tags) if (c.tag(t) != null) _path(c, t).join(' > ')],
              'terrain': ?p.terrain,
              'visits': [
                for (final v in p.newestVisits)
                  {
                    'date': _visitDate(v),
                    'amounts': {for (final e in v.amounts.entries) if (c.tag(e.key) != null) _path(c, e.key).join(' > '): amountNames[e.value].toLowerCase()},
                    ...conditionRows(v.conditions),
                    if (v.notes.isNotEmpty) 'description': v.notes,
                  }
              ],
            }
          }
      ]
    });

/// One row per visit; a place without visits has one row.
String toCsv(Collection c) {
  String cell(Object? v) {
    var s = '${v ?? ''}';
    // A spreadsheet would run text that starts like a formula.
    if (v is String && RegExp(r'^[=+\-@\t\r]').hasMatch(s) && double.tryParse(s) == null) s = "'$s";
    return RegExp('[",\r\n]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  final fields = ['weather', 'temperature', 'rain_mm', 'rain_level', for (final f in extraFields) f.key];
  final rows = <List<Object?>>[
    ['name', 'latitude', 'longitude', 'label', 'description', 'tags', 'terrain', 'visit_date', 'amounts', ...fields, 'visit_description']
  ];
  for (final p in c.places) {
    final tags = [for (final t in p.tags) if (c.tag(t) != null) _path(c, t).join(' > ')].join('; ');
    for (final v in p.visits.isEmpty ? <Visit?>[null] : p.newestVisits) {
      final cond = v == null ? const <String, String>{} : conditionRows(v.conditions);
      rows.add([
        p.name, p.latitude, p.longitude, p.label, p.notes, tags, p.terrain, v == null ? '' : _visitDate(v),
        v?.amounts.entries.where((e) => c.tag(e.key) != null).map((e) => '${_path(c, e.key).join(' > ')}: ${amountNames[e.value].toLowerCase()}').join('; '),
        for (final f in fields) cond[f], v?.notes
      ]);
    }
  }
  return rows.map((r) => r.map(cell).join(',')).join('\r\n');
}

List<List<String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[], quoted = false;
  final cell = StringBuffer();
  void endCell() {
    row.add(cell.toString());
    cell.clear();
  }

  void endRow() {
    endCell();
    if (row.any((x) => x.trim().isNotEmpty)) rows.add(row);
    row = [];
  }

  final s = text.startsWith('\uFEFF') ? text.substring(1) : text;
  for (var i = 0; i < s.length; i++) {
    final ch = s[i];
    if (quoted) {
      if (ch != '"') {
        cell.write(ch);
      } else if (i + 1 < s.length && s[i + 1] == '"') {
        cell.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (ch == '"') {
      quoted = true;
    } else if (ch == ',') {
      endCell();
    } else if (ch == '\n' || ch == '\r') {
      if (ch == '\r' && i + 1 < s.length && s[i + 1] == '\n') i++;
      endRow();
    } else {
      cell.write(ch);
    }
  }
  endRow();
  return rows;
}

class ImportedPlace {
  ImportedPlace(this.name, this.latitude, this.longitude);
  final String name;
  final double latitude, longitude;
  String label = '', notes = '';
  String? terrain;
  double? altitude;

  /// Category first, then the tag path.
  final List<List<String>> tags = [];
  final List<(Visit, Map<List<String>, int>)> visits = [];

  /// A place already in the collection with the same name within 50 m.
  Place? duplicateOf;
}

class ImportPreview {
  final List<ImportedPlace> places = [];
  final List<String> problems = [];
}

List<String> _split(String s) => s.split('>').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();

/// Reads a file without saving anything.
ImportPreview readImport(Collection c, String fileName, String text) {
  final out = ImportPreview();

  ImportedPlace? make(String where, String name, Object? lat, Object? lon) {
    double? n(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}'.trim());
    final a = n(lat), o = n(lon);
    if (name.trim().isEmpty) {
      out.problems.add('$where has no name');
    } else if (a == null || o == null || !a.isFinite || !o.isFinite || a.abs() > 90 || o.abs() > 180) {
      out.problems.add('$where, “${name.trim()}”, has no valid location');
    } else {
      final x = ImportedPlace(name.trim(), a, o);
      x.duplicateOf = c.places.where((p) => p.name.toLowerCase() == x.name.toLowerCase() && distance(p.latitude, p.longitude, a, o) < 50).firstOrNull;
      out.places.add(x);
      return x;
    }
    return null;
  }

  void visit(ImportedPlace x, String where, String date, Map<String, Object?> fields, Map<List<String>, int> amounts, String notes) {
    final v = _readVisit(date);
    if (v == null || v.date.isAfter(DateTime.now().add(const Duration(days: 1)))) {
      out.problems.add('$where: the visit date “$date” was skipped');
      return;
    }
    String? s(String k) => '${fields[k] ?? ''}'.trim().isEmpty ? null : '${fields[k]}'.trim();
    double? d(String k) => double.tryParse(s(k) ?? '');
    final level = int.tryParse(s('rain_level') ?? '');
    v.conditions = Conditions(
        weather: weatherKinds.where((w) => w.toLowerCase() == s('weather')?.toLowerCase()).firstOrNull,
        temperature: d('temperature'), rainMm: d('rain_mm'), rain: level != null && level >= 0 && level <= 2 ? level : null,
        extra: {for (final f in extraFields) f.key: ?d(f.key)});
    if (!v.conditions.isEmpty) v.conditions.source = ConditionSource.user;
    v.notes = notes;
    x.visits.add((v, amounts));
  }

  int amount(String s) => amountNames.indexWhere((n) => n.toLowerCase() == s.trim().toLowerCase());
  String? terrain(Object? t) => terrainKinds.where((k) => k.toLowerCase() == '${t ?? ''}'.trim().toLowerCase()).firstOrNull;

  if (fileName.toLowerCase().endsWith('.csv')) {
    final rows = parseCsv(text);
    if (rows.isEmpty) throw const FormatException('The file is empty.');
    final head = rows.first.map((h) => h.trim().toLowerCase()).toList();
    int col(List<String> names) => head.indexWhere(names.contains);
    final iName = col(['name', 'title']), iLat = col(['latitude', 'lat']), iLon = col(['longitude', 'lon', 'lng', 'long']);
    if (iName < 0 || iLat < 0 || iLon < 0) throw const FormatException('The first row must have name, latitude and longitude.');
    final seen = <String, ImportedPlace>{};
    for (final (i, r) in rows.skip(1).indexed) {
      // Undo the leading apostrophe added on export.
      String at(int k) => k < 0 || k >= r.length ? '' : r[k].replaceFirstMapped(RegExp(r"^'([=+\-@])"), (m) => m[1]!);
      String get(String k) => at(head.indexOf(k));
      final where = 'Row ${i + 2}', key = '${at(iName)}|${at(iLat)}|${at(iLon)}';
      var x = seen[key];
      if (x == null) {
        x = make(where, at(iName), at(iLat), at(iLon));
        if (x == null) continue;
        seen[key] = x;
        x
          ..label = get('label')
          ..notes = get('description').isEmpty ? get('notes') : get('description')
          ..terrain = terrain(get('terrain'))
          ..tags.addAll(get('tags').split(';').map(_split).where((t) => t.isNotEmpty));
      }
      if (get('visit_date').trim().isNotEmpty) {
        visit(x, where, get('visit_date'), {for (final (k, h) in head.indexed) h: at(k)}, {
          for (final a in get('amounts').split(';'))
            if (a.lastIndexOf(':') case final k when k > 0 && amount(a.substring(k + 1)) >= 0) _split(a.substring(0, k)): amount(a.substring(k + 1))
        }, get('visit_description'));
      }
    }
    return out;
  }

  final json = jsonDecode(text);
  final features = json is Map && json['features'] is List ? json['features'] as List : (json is Map && json['type'] == 'Feature' ? [json] : null);
  if (features == null) throw const FormatException('This is not a GeoJSON file with places.');
  for (final (i, f) in features.indexed) {
    final where = 'Place ${i + 1}', g = f is Map ? f['geometry'] : null;
    final m = f is Map && f['properties'] is Map ? (f['properties'] as Map).cast<String, Object?>() : <String, Object?>{};
    if (g is! Map || g['type'] != 'Point' || g['coordinates'] is! List || (g['coordinates'] as List).length < 2) {
      out.problems.add('$where is not a single point');
      continue;
    }
    final at = g['coordinates'] as List, x = make(where, '${m['name'] ?? m['title'] ?? ''}', at[1], at[0]);
    if (x == null) continue;
    x
      ..altitude = at.length > 2 && at[2] is num ? (at[2] as num).toDouble() : null
      ..label = '${m['label'] ?? ''}'
      ..notes = '${m['description'] ?? m['notes'] ?? ''}'
      ..terrain = terrain(m['terrain']);
    if (m['tags'] case final List t) x.tags.addAll(t.map((s) => _split('$s')).where((s) => s.isNotEmpty));
    if (m['visits'] case final List visits) {
      for (final v in visits.whereType<Map>()) {
        visit(x, where, '${v['date'] ?? ''}', v.cast<String, Object?>(), {
          if (v['amounts'] case final Map a)
            for (final e in a.entries) if (amount('${e.value}') >= 0) _split('${e.key}'): amount('${e.value}')
        }, '${v['description'] ?? ''}');
      }
    }
  }
  return out;
}

/// Finds a tag by its path, adding what is missing. A path without a known
/// category goes under the first one.
String tagForPath(Collection c, List<String> path) {
  bool same(String a, String b) => a.toLowerCase() == b.toLowerCase();
  if (path.length == 1) {
    final known = c.tags.where((t) => same(t.name, path.first)).firstOrNull;
    if (known != null) return known.id;
  }
  var names = path;
  var category = c.categories.where((x) => same(x.name, path.first)).firstOrNull;
  if (category != null && path.length > 1) {
    names = path.sublist(1);
  } else if (category == null && path.length > 1) {
    c.categories.add(category = Category(id: newId(), name: path.first));
    names = path.sublist(1);
  } else {
    if (c.categories.isEmpty) c.categories.add(Category(id: newId(), name: 'General'));
    category = c.categories.first;
  }
  String? parent;
  for (final n in names) {
    var t = c.children(category.id, parent).where((t) => same(t.name, n)).firstOrNull;
    if (t == null) c.tags.add(t = Tag(id: newId(), name: n, categoryId: category.id, parentId: parent));
    parent = t.id;
  }
  return parent!;
}

/// Adds the reviewed places. Duplicates are skipped unless [keepDuplicates].
List<Place> applyImport(Collection c, ImportPreview preview, {required bool keepDuplicates}) {
  final added = <Place>[];
  for (final x in preview.places) {
    if (x.duplicateOf != null && !keepDuplicates) continue;
    final p = Place(
        id: newId(), name: x.name, latitude: x.latitude, longitude: x.longitude, label: x.label, notes: x.notes, terrain: x.terrain,
        altitude: x.altitude, source: 'import', tags: {for (final t in x.tags) tagForPath(c, t)});
    for (final (v, amounts) in x.visits) {
      amounts.forEach((path, n) {
        final id = tagForPath(c, path);
        v.amounts[id] = n;
        if (n > 0) p.tags.add(id);
      });
      p.visits.add(v);
    }
    c.places.add(p);
    added.add(p);
  }
  return added;
}
