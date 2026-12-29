import 'dart:math' as math;

import 'models.dart';

/// Distance in metres between two points.
double distance(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371000.0, d = math.pi / 180;
  final a = math.pow(math.sin((lat2 - lat1) * d / 2), 2) +
      math.cos(lat1 * d) * math.cos(lat2 * d) * math.pow(math.sin((lon2 - lon1) * d / 2), 2);
  return 2 * r * math.asin(math.min(1, math.sqrt(a)));
}

/// Any chosen tag within a category, and every chosen category.
/// A tag also matches everything under it. No tags matches everything.
bool matchesTags(Collection c, Set<String> placeTags, Set<String> chosen) {
  final byCategory = <String, List<String>>{};
  for (final id in chosen) {
    final t = c.tag(id);
    if (t != null) (byCategory[t.categoryId] ??= []).add(id);
  }
  if (byCategory.isEmpty) return chosen.isEmpty;
  return byCategory.values.every((ids) => ids.any((i) => placeTags.any((p) => c.isUnder(p, i))));
}

bool matchesFilter(Collection c, Place p, PlaceFilter f, {String query = '', DateTime? now}) {
  if (!matchesTags(c, p.tags, f.tags)) return false;
  if (f.terrain.isNotEmpty && !f.terrain.contains(p.terrain)) return false;
  if (f.dates != null || f.weather.isNotEmpty || f.temperature != null) {
    final today = now ?? DateTime.now();
    // All parts must hold for the same visit.
    final ok = p.visits.any((v) {
      if (f.dates == 'year' && v.date.year != today.year) return false;
      if (f.dates == '30' && (v.precision != DatePrecision.day || today.difference(v.date).inDays > 30)) return false;
      if (f.weather.isNotEmpty && !f.weather.contains(v.conditions.weather)) return false;
      final t = v.conditions.temperature;
      return switch (f.temperature) {
        null => true,
        'cold' => t != null && t < 10,
        'mild' => t != null && t >= 10 && t <= 20,
        _ => t != null && t > 20,
      };
    });
    if (!ok) return false;
  }
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  final names = p.tags.map((t) => c.tag(t)?.name ?? '').join(' ');
  return '${p.name} ${p.label} $names ${p.notes}'.toLowerCase().contains(q);
}

List<Place> rulePlaces(Collection c, AlertRule r) =>
    r.tags.isEmpty ? [] : c.places.where((p) => matchesTags(c, p.tags, r.tags)).toList();

/// Enabled rules that match a place that is not muted. Tags only.
List<AlertRule> rulesFor(Collection c, Place p) => p.muted
    ? []
    : c.rules.where((r) => r.enabled && r.tags.isNotEmpty && matchesTags(c, p.tags, r.tags)).toList();

/// One place to watch, ready for the native side.
class AlertTarget {
  AlertTarget(this.collection, this.place, this.rules);
  final Collection collection;
  final Place place;
  final List<AlertRule> rules;
  double get radius => rules.map((r) => r.radius).reduce(math.max);

  Map<String, Object> toMap() => {
        'id': '${collection.id}|${place.id}',
        'lat': place.latitude,
        'lon': place.longitude,
        'radius': radius,
        'title': place.name,
        'body': '${collection.name} · ${rules.map((r) => r.name).join(', ')}',
        'createdAt': place.createdAt.millisecondsSinceEpoch / 1000,
      };
}

List<AlertTarget> alertTargets(Iterable<Collection> collections) => [
      for (final c in collections)
        if (c.active)
          for (final p in c.places)
            if (rulesFor(c, p) case final rules when rules.isNotEmpty) AlertTarget(c, p, rules)
    ];

// ---------------------------------------------------------------- Suggest

class DayConditions {
  DayConditions({required this.month, required this.conditions, this.date});
  final int month;
  final Conditions conditions;
  final DateTime? date;
}

const monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String num1(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

String monthsText(Set<int> months) {
  final a = months.toList()..sort();
  final runs = <String>[];
  for (var i = 0; i < a.length;) {
    var j = i;
    while (j + 1 < a.length && a[j + 1] == a[j] + 1) {
      j++;
    }
    runs.add(j - i > 1 ? '${monthNames[a[i] - 1]} to ${monthNames[a[j] - 1]}' : a.sublist(i, j + 1).map((m) => monthNames[m - 1]).join(', '));
    i = j + 1;
  }
  return runs.join(', ');
}

String rangeText(Range r, String unit) => r.low != null && r.high != null
    ? '${num1(r.low!)} to ${num1(r.high!)} $unit'
    : r.low != null
        ? '${num1(r.low!)} $unit or more'
        : '${num1(r.high!)} $unit or less';

/// One part of the best conditions compared with a day. [ok] is null when the
/// day's value is not known.
class PartCheck {
  const PartCheck(this.name, this.ok, this.want, this.now);
  final String name, want, now;
  final bool? ok;
}

List<PartCheck> checkParts(BestConditions b, DayConditions d) {
  final c = d.conditions;
  return [
    if (b.months.isNotEmpty) PartCheck('Season', b.months.contains(d.month), monthsText(b.months), monthNames[d.month - 1]),
    for (final f in [temperatureField, ...extraFields])
      if (b.ranges[f.key] case final r? when !r.isEmpty)
        PartCheck(f.name, c.value(f.key) == null ? null : r.contains(c.value(f.key)!), rangeText(r, f.unit),
            c.value(f.key) == null ? 'Not known' : '${num1(c.value(f.key)!)} ${f.unit}'),
    if (b.afterRain)
      PartCheck('Recent rain', c.rain == null ? null : c.rain! > 0, '5 mm or more in 3 days',
          c.rainMm != null ? '${num1(c.rainMm!)} mm' : c.rain == null ? 'Not known' : rainNames[c.rain!]),
    if (b.weather.isNotEmpty)
      PartCheck('Weather', c.weather == null ? null : b.weather.contains(c.weather), b.weather.join(' or '), c.weather ?? 'Not known'),
  ];
}

const dayLevels = ['Not now', 'Fair', 'Good'];

/// 2 good, 1 fair, 0 not now, null when nothing is known. Parts that are not
/// known are left out, but keep the day from being good.
int? dayLevel(BestConditions b, DayConditions d) {
  final parts = checkParts(b, d);
  final known = parts.where((p) => p.ok != null).toList();
  if (known.isEmpty) return null;
  final failed = known.where((p) => !p.ok!).toList();
  if (failed.isEmpty) return known.length == parts.length ? 2 : 1;
  return failed.length == 1 && known.length > 1 && failed.first.name != 'Season' ? 1 : 0;
}

/// Best conditions of a tag, or of its nearest parent that has some.
BestConditions? bestFor(Collection c, String tagId) {
  for (final t in c.lineage(tagId)) {
    if (t.best != null) return t.best;
  }
  return null;
}

class TagIdea {
  TagIdea(this.collection, this.tag, this.level, this.parts, this.places);
  final Collection collection;
  final Tag tag;
  final int level, places;
  final List<PartCheck> parts;
}

List<TagIdea> tagIdeas(Iterable<Collection> collections, DayConditions d) => [
      for (final c in collections)
        for (final t in c.tags)
          if (t.best != null && t.best!.hasDayPart)
            TagIdea(c, t, dayLevel(t.best!, d) ?? 0, checkParts(t.best!, d),
                c.places.where((p) => matchesTags(c, p.tags, {t.id})).length)
    ]..sort((a, b) => b.level != a.level ? b.level - a.level : b.places - a.places);

class PastResults {
  PastResults(this.visits, this.found, this.average);
  final int visits, found;

  /// 0 to 2.
  final double average;
}

/// The highest amount in a visit for a tag or anything under it.
int? foundIn(Collection c, Visit v, String? tagId) {
  int? best;
  v.amounts.forEach((id, n) {
    if (c.tag(id) != null && (tagId == null || c.isUnder(id, tagId))) best = math.max(best ?? 0, n);
  });
  return best;
}

PastResults? pastResults(Collection c, Place p, String? tagId) {
  final a = [for (final v in p.visits) ?foundIn(c, v, tagId)];
  if (a.isEmpty) return null;
  return PastResults(a.length, a.where((n) => n > 0).length, a.reduce((x, y) => x + y) / a.length);
}

/// Visits where a tag was found, or looked for and not found.
List<(Place, Visit)> visitsWith(Collection c, String tagId, {required bool found}) => [
      for (final p in c.places)
        for (final v in p.visits)
          if (foundIn(c, v, tagId) case final n? when (n > 0) == found) (p, v)
    ];

/// Best conditions proposed from visits where something was found. Keeps the
/// parts that visits say nothing about.
BestConditions learnFrom(Collection c, String tagId, BestConditions current) {
  final finds = visitsWith(c, tagId, found: true);
  final b = current.copy();
  if (finds.isEmpty) return b;
  final months = {for (final (_, v) in finds) if (v.precision != DatePrecision.year) v.date.month};
  if (months.isNotEmpty) {
    b.months
      ..clear()
      ..addAll(months);
  }
  void range(String key, double pad, double min, double max) {
    final a = [for (final (_, v) in finds) ?v.conditions.value(key)];
    if (a.isEmpty) return;
    b.ranges[key] = Range(math.max(min, a.reduce(math.min) - pad), math.min(max, a.reduce(math.max) + pad));
  }

  range('temperature', 2, -60, 60);
  range('humidity', 5, 0, 100);
  final terrain = {for (final (p, _) in finds) ?p.terrain};
  if (terrain.isNotEmpty) {
    b.terrain
      ..clear()
      ..addAll(terrain);
  }
  final rain = [for (final (_, v) in finds) ?v.conditions.rain];
  if (rain.isNotEmpty && rain.where((r) => r > 0).length * 3 >= rain.length * 2) b.afterRain = true;
  return b;
}

// ------------------------------------------------------------ Best places

class CriterionResult {
  CriterionResult(this.criterion, this.importance, this.value, this.text);
  final Criterion criterion;
  final int importance;

  /// 0 to 1, or null when not known.
  final double? value;
  final String text;
}

class PlaceScore {
  PlaceScore(this.place, this.level, this.score, this.results, this.missing);
  final Place place;

  /// 0 low, 1 medium, 2 high.
  final int level;
  final double score;
  final List<CriterionResult> results;

  /// Important criteria that are not known, which keep the place below high.
  final List<Criterion> missing;
}

const levelNames = ['Low', 'Medium', 'High'];

List<Criterion> offeredCriteria(Collection c) => Criterion.values
    .where((k) => switch (k) {
          Criterion.past => c.records(RecordedField.amounts),
          Criterion.terrain => c.records(RecordedField.terrain),
          _ => true,
        })
    .toList();

PlaceScore scorePlace(Collection c, Goal g, Place p, {DayConditions? day, (double, double)? here, DateTime? now}) {
  final today = now ?? DateTime.now();
  // Best conditions that apply: the place's tags, limited to what the goal is about.
  final all = <Tag>{
    for (final t in p.tags)
      ?c.lineage(t).where((x) => x.best != null).firstOrNull
  };
  final about = all.where((t) => g.tags.any((q) => c.isUnder(t.id, q) || c.isUnder(q, t.id))).toList();
  final tags = about.isNotEmpty ? about : all.toList();

  (double?, String) value(Criterion k) {
    switch (k) {
      case Criterion.conditions:
        if (tags.isEmpty) return (null, 'Its tags have no best conditions yet');
        if (day == null) return (null, 'No forecast');
        (Tag, int)? top;
        for (final t in tags) {
          final l = dayLevel(t.best!, day);
          if (l != null && (top == null || l > top.$2)) top = (t, l);
        }
        if (top == null) return (null, 'Conditions are not known');
        final bad = checkParts(top.$1.best!, day).where((x) => x.ok != true);
        return (top.$2 / 2, '${top.$1.name}: ${bad.isEmpty ? 'everything fits' : bad.map((x) => '${x.name.toLowerCase()} is ${x.now}, best ${x.want}').join('; ')}');
      case Criterion.past:
        final wanted = c.countable(g.tags).toList();
        final a = [for (final t in wanted.isEmpty ? <String?>[null] : wanted) ?pastResults(c, p, t)]
          ..sort((x, y) => y.average.compareTo(x.average));
        if (a.isEmpty) return (null, 'Not tried yet');
        return (a.first.average / 2, 'Found on ${a.first.found} of ${a.first.visits} ${a.first.visits == 1 ? 'visit' : 'visits'}');
      case Criterion.terrain:
        final want = {for (final t in tags) ...t.best!.terrain};
        if (p.terrain == null) return (null, 'Terrain not recorded');
        if (want.isEmpty) return (null, 'No best terrain set');
        return (want.contains(p.terrain) ? 1 : 0, p.terrain!);
      case Criterion.near:
        if (here == null) return (null, 'Location is not known');
        final d = distance(here.$1, here.$2, p.latitude, p.longitude);
        return (((10000 - d) / 9000).clamp(0, 1).toDouble(), '${distanceText(d)} away');
      case Criterion.rested:
        final recent = p.newestVisits.where((v) => v.precision == DatePrecision.day && today.difference(v.date).inDays < 14).firstOrNull;
        if (recent != null) return (0, 'Last visit ${dateText(recent)}');
        return (1, p.visits.isEmpty ? 'No visits yet' : 'Last visit ${dateText(p.newestVisits.first)}');
      case Criterion.untried:
        return p.visits.isEmpty ? (1, 'No visits yet') : (0, 'Visited ${dateText(p.newestVisits.first)}');
    }
  }

  final results = [
    for (final k in offeredCriteria(c))
      if (g.weights[k] case final w? when w > 0)
        if (value(k) case (final v, final text)) CriterionResult(k, w, v, text)
  ];
  final known = results.where((r) => r.value != null).toList();
  // Musts limit the rating and do not raise it, unless there is nothing else.
  final others = known.where((r) => r.importance < 3).toList();
  final used = others.isEmpty ? known : others;
  final weight = used.fold<int>(0, (s, r) => s + math.min(r.importance, 2));
  final score = weight == 0 ? 0.0 : used.fold<double>(0, (s, r) => s + math.min(r.importance, 2) * r.value!) / weight;
  final missing = [for (final r in results) if (r.value == null && r.importance > 1) r.criterion];
  var level = score >= .7 ? 2 : (score >= .4 ? 1 : 0);
  final musts = known.where((r) => r.importance == 3);
  if (missing.isNotEmpty || musts.any((r) => r.value! < .7)) level = math.min(level, 1);
  if (musts.any((r) => r.value == 0)) level = 0;
  return PlaceScore(p, level, score, results, missing);
}

List<PlaceScore> rankPlaces(Collection c, Goal g, {DayConditions? day, (double, double)? here, DateTime? now}) => [
      for (final p in c.places)
        if (g.tags.isEmpty || matchesTags(c, p.tags, g.tags)) scorePlace(c, g, p, day: day, here: here, now: now)
    ]..sort((a, b) => b.level != a.level ? b.level - a.level : b.score.compareTo(a.score));

/// Days that deserve a "good day" notification.
List<(DayConditions, List<PlaceScore>)> goodDays(Collection c, Goal g, List<DayConditions> forecast, {(double, double)? here, DateTime? now}) => [
      for (final d in forecast)
        if (!g.weekendsOnly || d.date!.weekday >= DateTime.saturday)
          if (rankPlaces(c, g, day: d, here: here, now: now).where((s) => s.level >= g.minLevel).toList() case final top when top.isNotEmpty) (d, top)
    ];

/// "chance" where amounts are recorded, "match" elsewhere.
String levelWord(Collection c) => c.records(RecordedField.amounts) ? 'chance' : 'match';

// ----------------------------------------------------------------- Visits

/// What is still worth adding to a visit that was logged quickly.
List<String> missingDetails(Collection c, Place p, Visit v) => [
      if (c.countable(p.tags).isNotEmpty && v.amounts.isEmpty) 'how much you found',
      if (v.conditions.source != ConditionSource.waiting) ...[
        if (c.records(RecordedField.weather) && v.conditions.weather == null) 'weather',
        if (c.records(RecordedField.temperature) && v.conditions.temperature == null) 'temperature',
      ],
    ];

// ------------------------------------------------------------------- Text

String distanceText(double m) => m < 1000 ? '${(m / 10).round() * 10} m' : '${num1((m / 100).round() / 10)} km';

String dayText(DateTime d) => '${monthNames[d.month - 1]} ${d.day}, ${d.year}';
String dateText(Visit v) => switch (v.precision) {
      DatePrecision.year => '${v.date.year}',
      DatePrecision.month => '${monthNames[v.date.month - 1]} ${v.date.year}',
      DatePrecision.day => dayText(v.date),
    };

String conditionsText(Conditions c, {bool full = false}) => [
      ?c.weather,
      if (c.temperature != null) '${num1(c.temperature!)} °C',
      if (c.rainMm != null) c.rainMm! < 1 ? 'no rain before' : '${c.rainMm!.round()} mm of rain before'
      else if (c.rain != null) ['no rain before', 'some rain before', 'a lot of rain before'][c.rain!],
      for (final f in extraFields)
        if (c.extra[f.key] != null && (full || f.key == 'humidity')) '${f.name.toLowerCase()} ${num1(c.extra[f.key]!)}${f.unit == '%' ? '%' : ' ${f.unit}'}',
      if (c.source == ConditionSource.waiting) 'weather fills in later',
    ].join(' · ');

String visitText(Collection c, Visit v) {
  final amounts = [for (final e in v.amounts.entries) if (c.tag(e.key) != null) '${c.tag(e.key)!.name}: ${amountNames[e.value].toLowerCase()}'].join(', ');
  final t = [amounts, conditionsText(v.conditions)].where((s) => s.isNotEmpty).join(' · ');
  return t.isEmpty ? 'Visited' : t;
}

String count(int n, String one, [String? many]) => '$n ${n == 1 ? one : many ?? '${one}s'}';
