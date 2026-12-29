import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as path;

import 'core/logic.dart';
import 'core/models.dart';
import 'data/collection_store.dart';
import 'data/transfer.dart';
import 'services/native.dart';
import 'services/weather.dart';

typedef PlaceRef = ({Collection collection, Place place});
typedef VisitRef = ({Collection collection, Place place, Visit visit});

/// Everything the screens show, and every change they can make.
class AppState extends ChangeNotifier {
  AppState({required this.root, required this.native, required this.weather, DateTime Function()? clock}) : now = clock ?? DateTime.now {
    _file = AppFile(root);
    _load();
  }

  final Directory root;
  final Native native;
  final WeatherSource weather;
  final DateTime Function() now;
  late final AppFile _file;

  final List<Collection> collections = [];
  final Map<String, CollectionStore> _stores = {};

  /// Collections that could not be opened, kept on the phone untouched.
  final List<String> unreadable = [];
  final List<Map<String, dynamic>> _unreadableEntries = [];

  LocationAccess access = LocationAccess.notAsked;
  bool notifications = false;
  Position? here;

  List<DayConditions> forecast = [];
  DateTime? forecastAt;
  Position? _forecastArea;

  /// Set while exploring; visits logged meanwhile carry this id.
  String? explorationId;
  DateTime? explorationStart;

  Iterable<Collection> get active => collections.where((c) => c.active);
  CollectionStore store(Collection c) => _stores[c.id]!;
  Collection? collection(String? id) => collections.where((c) => c.id == id).firstOrNull;
  (double, double)? get herePoint => here == null ? null : (here!.latitude, here!.longitude);
  double? distanceTo(Place p) => here == null ? null : distance(here!.latitude, here!.longitude, p.latitude, p.longitude);

  // ------------------------------------------------------------- Loading

  void _load() {
    final data = _file.read();
    for (final m in ((data['collections'] as List?) ?? []).cast<Map<String, dynamic>>()) {
      final c = Collection(id: m['id'], name: m['name'], icon: m['icon'], color: m['color'], active: m['active'] == true);
      try {
        final s = CollectionStore(root, c.id)..loadInto(c);
        _stores[c.id] = s;
        collections.add(c);
      } catch (e) {
        debugPrint('Could not open a collection: $e');
        unreadable.add(c.name);
        _unreadableEntries.add(m);
      }
    }
    explorationId = data['exploration'] as String?;
    explorationStart = DateTime.tryParse(data['explorationStart'] as String? ?? '');
    _removeUnusedPhotos();
  }

  void _saveApp() => _file.write({
        'version': 1,
        'collections': [
          for (final c in collections) {'id': c.id, 'name': c.name, 'icon': c.icon, 'color': c.color, 'active': c.active},
          ..._unreadableEntries,
        ],
        'exploration': explorationId,
        'explorationStart': explorationStart?.toIso8601String(),
      });

  StreamSubscription<Position>? _positions;

  Future<void> start(void Function(String id) onOpen) async {
    await refreshAccess();
    await native.onOpen(onOpen);
    _sync();
    unawaited(retryWaiting());
  }

  Future<void> refreshAccess() async {
    final (location, notify) = await native.status();
    access = location;
    notifications = notify;
    if (access == LocationAccess.whileUsing || access == LocationAccess.always) {
      _positions ??= native.positions().listen(_moved, onError: (_) {});
    } else {
      await _positions?.cancel();
      _positions = null;
      here = null;
    }
    notifyListeners();
  }

  void _moved(Position p) {
    here = p;
    final area = _forecastArea;
    if (area == null || distance(area.latitude, area.longitude, p.latitude, p.longitude) > 20000) unawaited(refreshForecast());
    notifyListeners();
  }

  bool _closed = false;

  @override
  void dispose() {
    _closed = true;
    _positions?.cancel();
    for (final s in _stores.values) {
      s.close();
    }
    super.dispose();
  }

  // ------------------------------------------------------------ Changes

  /// After any change: tell the screens and the background alerts.
  void _changed() {
    notifyListeners();
    _sync();
  }

  /// Redraw after a change that is not saved, such as the map filter.
  void touch() => notifyListeners();

  void _sync() {
    unawaited(native.setTargets([for (final t in alertTargets(collections)) t.toMap()]));
    unawaited(native.scheduleDays(goodDayNotices()));
  }

  void addCollection(Collection c) {
    if (collections.isEmpty) c.active = true;
    _stores[c.id] = CollectionStore(root, c.id)..saveSetup(c);
    collections.add(c);
    _saveApp();
    _changed();
  }

  void deleteCollection(Collection c) {
    if (collections.length < 2) return;
    final s = _stores.remove(c.id)!..close();
    collections.remove(c);
    _saveApp();
    s.folder.deleteSync(recursive: true);
    _changed();
  }

  void setActive(Collection c, bool on) {
    c.active = on;
    _saveApp();
    _changed();
  }

  /// Saves name, look, categories, tags, rules, filters and goals.
  void saveSetup(Collection c) {
    store(c).saveSetup(c);
    _saveApp();
    _changed();
  }

  void savePlace(Collection c, Place p) {
    final i = c.places.indexWhere((x) => x.id == p.id);
    i < 0 ? c.places.add(p) : c.places[i] = p;
    store(c).savePlaces([p]);
    _changed();
  }

  void deletePlace(Collection c, Place p) {
    c.places.removeWhere((x) => x.id == p.id);
    store(c).deletePlace(p.id);
    for (final f in [?p.photo, for (final v in p.visits) ...v.photos]) {
      _deletePhoto(c, f);
    }
    _changed();
  }

  /// Tags under a deleted tag move up one level.
  void deleteTag(Collection c, Tag t) {
    for (final x in c.tags) {
      if (x.parentId == t.id) x.parentId = t.parentId;
    }
    c.tags.remove(t);
    final touched = c.places.where((p) => p.tags.contains(t.id) || p.visits.any((v) => v.amounts.containsKey(t.id))).toList();
    for (final p in touched) {
      p.tags.remove(t.id);
      for (final v in p.visits) {
        v.amounts.remove(t.id);
      }
    }
    for (final r in c.rules) {
      r.tags.remove(t.id);
    }
    for (final g in c.goals) {
      // Without tags a goal covers every place, so do not let it notify unasked.
      if (g.tags.remove(t.id) && g.tags.isEmpty) g.notify = false;
    }
    for (final f in c.savedFilters) {
      f.filter.tags.remove(t.id);
    }
    c.savedFilters.removeWhere((f) => f.filter.count == 0);
    c.filter.tags.remove(t.id);
    store(c)
      ..savePlaces(touched)
      ..saveSetup(c);
    _changed();
  }

  /// Moves a tag, taking everything under it to the new category.
  void saveTag(Collection c, Tag t) {
    if (c.tag(t.id) == null) c.tags.add(t);
    for (final x in c.descendants(t.id)) {
      x.categoryId = t.categoryId;
    }
    saveSetup(c);
  }

  // ------------------------------------------------------------- Visits

  /// Saves at once; weather follows when the service answers.
  void saveVisit(Collection c, Place p, Visit v, {bool quick = false}) {
    // Finding something new there makes the place match that tag too.
    p.tags.addAll([for (final e in v.amounts.entries) if (e.value > 0) e.key]);
    v.needsDetails = quick && missingDetails(c, p, v).isNotEmpty;
    final i = p.visits.indexWhere((x) => x.id == v.id);
    final old = i < 0 ? null : p.visits[i];
    i < 0 ? p.visits.add(v) : p.visits[i] = v;
    for (final f in old?.photos ?? const <String>[]) {
      if (!v.photos.contains(f)) _deletePhoto(c, f);
    }
    savePlace(c, p);
    if (v.conditions.source == ConditionSource.waiting) unawaited(_fill((collection: c, place: p, visit: v)).then((ok) => ok ? _sync() : null));
  }

  void deleteVisit(Collection c, Place p, Visit v) {
    p.visits.removeWhere((x) => x.id == v.id);
    for (final f in v.photos) {
      _deletePhoto(c, f);
    }
    savePlace(c, p);
  }

  /// A visit now, waiting for its weather.
  Visit newVisit(Collection c) => Visit(id: newId(), date: now(), explorationId: explorationId, conditions: Conditions(source: wantsWeather(c) ? ConditionSource.waiting : ConditionSource.none));

  bool wantsWeather(Collection c) => c.records(RecordedField.weather) || c.records(RecordedField.temperature);

  /// Drops what the collection does not record.
  Conditions onlyRecorded(Collection c, Conditions x) {
    final y = x.copy();
    if (!c.records(RecordedField.weather)) {
      y
        ..weather = null
        ..rain = null
        ..extra.clear();
    }
    if (!c.records(RecordedField.temperature)) y.temperature = null;
    return y;
  }

  /// Weather records for a place and day. Waiting when there is no signal.
  Future<Conditions> conditionsFor(Collection c, double lat, double lon, DateTime when, DatePrecision precision, {bool hasTime = true}) async {
    if (!wantsWeather(c) || precision != DatePrecision.day || when.isAfter(now().add(const Duration(hours: 1)))) return Conditions();
    try {
      final x = await weather.at(lat, lon, when, hasTime: hasTime);
      return x == null ? Conditions() : onlyRecorded(c, x);
    } catch (_) {
      return Conditions(source: ConditionSource.waiting);
    }
  }

  Future<bool> _fill(VisitRef r) async {
    final v = r.visit, date = v.date;
    final x = await conditionsFor(r.collection, r.place.latitude, r.place.longitude, date, v.precision, hasTime: v.hasTime);
    if (_closed) return false;
    // The visit may have been edited, moved or deleted while waiting.
    final place = collection(r.collection.id)?.place(r.place.id);
    final visit = place?.visits.where((y) => y.id == v.id).firstOrNull;
    if (visit == null || visit.conditions.source != ConditionSource.waiting || visit.date != date || x.source == ConditionSource.waiting) return false;
    visit.conditions = x;
    if (visit.needsDetails) visit.needsDetails = missingDetails(r.collection, place!, visit).isNotEmpty;
    store(r.collection).savePlaces([place!]);
    notifyListeners();
    return true;
  }

  bool _retrying = false;

  /// Fills in visits that were logged without a signal.
  Future<void> retryWaiting() async {
    if (_retrying) return;
    _retrying = true;
    try {
      final waiting = [for (final r in allVisits()) if (r.visit.conditions.source == ConditionSource.waiting) r];
      for (final r in waiting) {
        if (!await _fill(r)) break;
      }
      if (waiting.isNotEmpty) _sync();
    } finally {
      _retrying = false;
    }
  }

  Iterable<VisitRef> allVisits() sync* {
    for (final c in collections) {
      for (final p in [...c.places]) {
        for (final v in [...p.visits]) {
          yield (collection: c, place: p, visit: v);
        }
      }
    }
  }

  // --------------------------------------------------------- Exploring

  void startExploring() {
    explorationId = newId();
    explorationStart = now();
    _saveApp();
    notifyListeners();
  }

  List<VisitRef> get explored => [for (final r in allVisits()) if (explorationId != null && r.visit.explorationId == explorationId) r]
    ..sort((a, b) => a.visit.date.compareTo(b.visit.date));

  /// [shared] replaces the weather of every visit the user did not change.
  void finishExploring({Conditions? shared}) {
    if (shared != null) {
      for (final r in explored) {
        if (r.visit.conditions.source == ConditionSource.user) continue;
        r.visit.conditions = onlyRecorded(r.collection, shared);
        r.visit.needsDetails = missingDetails(r.collection, r.place, r.visit).isNotEmpty;
        store(r.collection).savePlaces([r.place]);
      }
    }
    explorationId = null;
    explorationStart = null;
    _saveApp();
    _changed();
  }

  /// The closest place not logged yet in this exploration.
  PlaceRef? get nextToLog {
    final done = {for (final r in explored) r.place.id};
    final a = [for (final c in active) for (final p in c.places) if (!done.contains(p.id)) (collection: c, place: p)];
    if (here == null || a.isEmpty) return null;
    a.sort((x, y) => distanceTo(x.place)!.compareTo(distanceTo(y.place)!));
    return a.first;
  }

  // ------------------------------------------------------------- Nearby

  List<AlertTarget> get nearby {
    if (here == null) return [];
    return alertTargets(collections).where((t) => distanceTo(t.place)! <= t.radius).toList()
      ..sort((a, b) => distanceTo(a.place)!.compareTo(distanceTo(b.place)!));
  }

  // ----------------------------------------------------------- Forecast

  bool _loadingForecast = false;
  bool forecastFailed = false;

  Future<void> refreshForecast({bool force = false}) async {
    final p = here, at = forecastAt;
    if (p == null || _loadingForecast) return;
    final moved = _forecastArea != null && distance(_forecastArea!.latitude, _forecastArea!.longitude, p.latitude, p.longitude) > 20000;
    if (!force && !moved && at != null && now().difference(at).inHours < 3 && at.day == now().day) return;
    _loadingForecast = true;
    try {
      final days = await weather.forecast(p.latitude, p.longitude);
      if (_closed) return;
      forecast = days;
      forecastAt = now();
      _forecastArea = p;
      forecastFailed = false;
      unawaited(retryWaiting());
      unawaited(native.scheduleDays(goodDayNotices()));
    } catch (_) {
      forecastFailed = true;
      // Do not ask again on every GPS update; the next refresh retries.
      _forecastArea ??= p;
      // Days that have passed are no longer a forecast.
      final n = now();
      forecast = forecast.where((d) => !d.date!.isBefore(DateTime(n.year, n.month, n.day))).toList();
    } finally {
      _loadingForecast = false;
      if (!_closed) notifyListeners();
    }
  }

  /// "Good day" notifications for 18:00 the evening before. Only the next three
  /// evenings: later ones would rest on a forecast that is too old by then.
  List<Map<String, Object>> goodDayNotices() {
    final out = <Map<String, Object>>[];
    if (forecastAt == null || !notifications) return out;
    final limit = forecastAt!.add(const Duration(days: 3));
    for (final c in active) {
      for (final g in c.goals.where((g) => g.notify)) {
        for (final (d, top) in goodDays(c, g, forecast, here: herePoint, now: now())) {
          final at = DateTime(d.date!.year, d.date!.month, d.date!.day - 1, 18);
          if (!at.isAfter(now()) || at.isAfter(limit)) continue;
          out.add({
            'id': 'day|${c.id}|${g.id}|${d.date!.toIso8601String().substring(0, 10)}',
            'at': at.millisecondsSinceEpoch / 1000,
            'title': 'Tomorrow looks good: ${g.name}',
            'body': '${conditionsText(d.conditions)}. Best: ${top.take(2).map((s) => s.place.name).join(', ')}',
          });
        }
      }
    }
    // iOS keeps at most 64 waiting notifications.
    out.sort((a, b) => (a['at'] as double).compareTo(b['at'] as double));
    return out.sublist(0, math.min(out.length, 30));
  }

  // ------------------------------------------------------ Photos, files

  File photoFile(Collection c, String name) => File(path.join(store(c).photos.path, name));

  Future<String> addPhoto(Collection c, String from) async {
    final ext = path.extension(from).toLowerCase(), name = '${newId()}${ext.isEmpty ? '.jpg' : ext}';
    await File(from).copy(photoFile(c, name).path);
    return name;
  }

  void _deletePhoto(Collection c, String name) {
    final f = photoFile(c, name);
    if (f.existsSync()) f.deleteSync();
  }

  /// Photos added to a form that was then cancelled.
  void _removeUnusedPhotos() {
    for (final c in collections) {
      final used = {for (final p in c.places) ...[?p.photo, for (final v in p.visits) ...v.photos]};
      for (final f in store(c).photos.listSync().whereType<File>()) {
        if (!used.contains(path.basename(f.path))) f.deleteSync();
      }
    }
  }

  List<Place> import(Collection c, ImportPreview preview, {required bool keepDuplicates}) {
    final added = applyImport(c, preview, keepDuplicates: keepDuplicates);
    store(c)
      ..saveSetup(c)
      ..savePlaces(added);
    _changed();
    return added;
  }
}
