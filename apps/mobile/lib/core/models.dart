import 'package:uuid/uuid.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

class Category {
  Category({required this.id, required this.name});
  final String id;
  String name;
}

class Tag {
  Tag({required this.id, required this.name, required this.categoryId, this.parentId, this.best});
  final String id;
  String name;
  String categoryId;
  String? parentId;

  /// Null when the tag has no best conditions of its own.
  BestConditions? best;
}

const weatherKinds = ['Sunny', 'Cloudy', 'Rain', 'Snow', 'Fog', 'Windy'];
const terrainKinds = [
  'Conifer forest', 'Hardwood forest', 'Mixed forest', 'Meadow', 'Wetland', 'Rocky', 'Burn area',
];

/// Rain level in the 3 days before.
const rainNames = ['None', 'Some', 'A lot'];
int rainLevel(num mm) => mm < 5 ? 0 : (mm < 25 ? 1 : 2);

/// Numeric weather fields besides temperature and rain. Conditions are stored
/// as rows, so a field added here needs no database change.
class NumField {
  const NumField(this.key, this.name, this.unit);
  final String key, name, unit;
}

const temperatureField = NumField('temperature', 'Temperature', '°C');
const extraFields = [
  NumField('humidity', 'Humidity', '%'),
  NumField('visibility', 'Visibility', 'km'),
  NumField('wind', 'Wind', 'km/h'),
];

enum ConditionSource { none, service, user, waiting }

/// Weather of a visit or of a forecast day.
class Conditions {
  Conditions({this.weather, this.temperature, this.rainMm, int? rain, Map<String, double>? extra, this.source = ConditionSource.none})
      : _rain = rain,
        extra = extra ?? {};

  String? weather;
  double? temperature;

  /// Measured total for the 3 days before. Null when only a level is known.
  double? rainMm;
  int? _rain;
  final Map<String, double> extra;
  ConditionSource source;

  int? get rain => rainMm != null ? rainLevel(rainMm!) : _rain;
  set rain(int? v) {
    _rain = v;
    rainMm = null;
  }

  double? value(String key) => key == 'temperature' ? temperature : extra[key];
  void setValue(String key, double? v) {
    if (key == 'temperature') {
      temperature = v;
    } else if (v == null) {
      extra.remove(key);
    } else {
      extra[key] = v;
    }
  }

  bool get isEmpty => weather == null && temperature == null && rain == null && extra.isEmpty;

  Conditions copy() => Conditions(
      weather: weather, temperature: temperature, rainMm: rainMm, rain: _rain, extra: {...extra}, source: source);
}

/// An inclusive range; either end can be open.
class Range {
  const Range(this.low, this.high);
  final double? low, high;
  bool get isEmpty => low == null && high == null;
  bool contains(double v) => (low == null || v >= low!) && (high == null || v <= high!);
}

class BestConditions {
  BestConditions({Set<int>? months, Map<String, Range>? ranges, this.afterRain = false, Set<String>? weather, Set<String>? terrain})
      : months = months ?? {},
        ranges = ranges ?? {},
        weather = weather ?? {},
        terrain = terrain ?? {};

  /// 1 to 12.
  final Set<int> months;

  /// By field key: temperature, humidity, visibility, wind.
  final Map<String, Range> ranges;
  bool afterRain;
  final Set<String> weather;

  /// Orders places. It does not affect the rating of a day.
  final Set<String> terrain;

  bool get hasDayPart => months.isNotEmpty || ranges.values.any((r) => !r.isEmpty) || afterRain || weather.isNotEmpty;
  bool get isEmpty => !hasDayPart && terrain.isEmpty;

  BestConditions copy() => BestConditions(
      months: {...months}, ranges: {...ranges}, afterRain: afterRain, weather: {...weather}, terrain: {...terrain});
}

enum DatePrecision { day, month, year }

const amountNames = ['None', 'Few', 'A lot'];

class Visit {
  Visit({
    required this.id,
    required this.date,
    this.precision = DatePrecision.day,
    this.hasTime = true,
    Map<String, int>? amounts,
    Conditions? conditions,
    this.notes = '',
    List<String>? photos,
    this.needsDetails = false,
    this.explorationId,
  })  : amounts = amounts ?? {},
        conditions = conditions ?? Conditions(),
        photos = photos ?? [];

  final String id;
  DateTime date;
  DatePrecision precision;
  bool hasTime;

  /// Tag id to 0 none, 1 few, 2 a lot.
  final Map<String, int> amounts;
  Conditions conditions;
  String notes;

  /// File names in the collection's photo folder.
  final List<String> photos;
  bool needsDetails;
  String? explorationId;

  Visit copy() => Visit(
      id: id, date: date, precision: precision, hasTime: hasTime, amounts: {...amounts}, conditions: conditions.copy(),
      notes: notes, photos: [...photos], needsDetails: needsDetails, explorationId: explorationId);
}

class Place {
  Place({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.label = '',
    this.notes = '',
    Set<String>? tags,
    this.terrain,
    this.altitude,
    this.accuracy,
    this.source = 'tap',
    this.photo,
    this.muted = false,
    DateTime? createdAt,
    List<Visit>? visits,
  })  : tags = tags ?? {},
        createdAt = createdAt ?? DateTime.now(),
        visits = visits ?? [];

  final String id;
  String name, label, notes;
  double latitude, longitude;
  final Set<String> tags;
  String? terrain;
  double? altitude, accuracy;

  /// gps, tap, exif or import.
  String source;
  String? photo;
  bool muted;
  final DateTime createdAt;
  final List<Visit> visits;

  List<Visit> get newestVisits => [...visits]..sort((a, b) => b.date.compareTo(a.date));
  String get pinLabel => label.isEmpty ? name : label;

  Place copy() => Place(
      id: id, name: name, latitude: latitude, longitude: longitude, label: label, notes: notes, tags: {...tags},
      terrain: terrain, altitude: altitude, accuracy: accuracy, source: source, photo: photo, muted: muted,
      createdAt: createdAt, visits: [...visits]);
}

class AlertRule {
  AlertRule({required this.id, required this.name, Set<String>? tags, this.radius = 500, this.enabled = true}) : tags = tags ?? {};
  final String id;
  String name;
  final Set<String> tags;

  /// Metres.
  double radius;
  bool enabled;
  AlertRule copy() => AlertRule(id: id, name: name, tags: {...tags}, radius: radius, enabled: enabled);
}

const temperatureBands = {'cold': 'Below 10 °C', 'mild': '10 to 20 °C', 'warm': 'Above 20 °C'};
const dateBands = {'30': 'Last 30 days', 'year': 'This year'};

class PlaceFilter {
  PlaceFilter({Set<String>? tags, this.dates, Set<String>? weather, this.temperature, Set<String>? terrain})
      : tags = tags ?? {},
        weather = weather ?? {},
        terrain = terrain ?? {};
  final Set<String> tags;
  String? dates;
  final Set<String> weather;
  String? temperature;
  final Set<String> terrain;

  int get count => tags.length + weather.length + terrain.length + (dates == null ? 0 : 1) + (temperature == null ? 0 : 1);
  PlaceFilter copy() => PlaceFilter(
      tags: {...tags}, dates: dates, weather: {...weather}, temperature: temperature, terrain: {...terrain});
}

class SavedFilter {
  SavedFilter({required this.id, required this.name, required this.filter});
  final String id;
  String name;
  final PlaceFilter filter;
}

enum Criterion {
  conditions('Conditions that day', 'Season, temperature, rain, humidity, visibility, wind and weather, from the best conditions of its tags'),
  past('Past results', 'How much you found there before'),
  terrain('Right terrain', 'From the best conditions of its tags'),
  near('Close by', 'Best within 1 km, nothing beyond 10 km'),
  rested('Not visited lately', 'No visit in the last 14 days'),
  untried('Not been yet', 'No visits recorded');

  const Criterion(this.label, this.help);
  final String label, help;
}

const importanceNames = ['Off', 'Some', 'A lot', 'Must'];

class Goal {
  Goal({required this.id, required this.name, Set<String>? tags, Map<Criterion, int>? weights, this.notify = false, this.minLevel = 2, this.weekendsOnly = false})
      : tags = tags ?? {},
        weights = weights ?? {};
  final String id;
  String name;

  /// Empty means every place in the collection.
  final Set<String> tags;

  /// 1 some, 2 a lot, 3 must. Missing means off.
  final Map<Criterion, int> weights;
  bool notify;

  /// 2 high only, 1 medium or high.
  int minLevel;
  bool weekendsOnly;
  Goal copy() => Goal(
      id: id, name: name, tags: {...tags}, weights: {...weights}, notify: notify, minLevel: minLevel, weekendsOnly: weekendsOnly);
}

/// What a collection records about its places and visits.
enum RecordedField {
  weather('Weather, rain, humidity, visibility, wind'),
  temperature('Temperature'),
  terrain('Terrain'),
  gps('Altitude and GPS accuracy'),
  amounts('How much was found');

  const RecordedField(this.label);
  final String label;
}

/// A fully independent set of places, tags and rules.
class Collection {
  Collection({
    required this.id,
    required this.name,
    this.icon = 'star',
    this.color = 0xFF2F4B8F,
    this.active = false,
    List<Category>? categories,
    List<Tag>? tags,
    List<Place>? places,
    List<AlertRule>? rules,
    List<SavedFilter>? savedFilters,
    List<Goal>? goals,
    Set<RecordedField>? fields,
  })  : categories = categories ?? [],
        tags = tags ?? [],
        places = places ?? [],
        rules = rules ?? [],
        savedFilters = savedFilters ?? [],
        goals = goals ?? [],
        fields = fields ?? {};

  final String id;
  String name, icon;
  int color;
  bool active;
  final List<Category> categories;
  final List<Tag> tags;
  final List<Place> places;
  final List<AlertRule> rules;
  final List<SavedFilter> savedFilters;
  final List<Goal> goals;
  final Set<RecordedField> fields;

  /// In use on the map; not saved.
  PlaceFilter filter = PlaceFilter();

  bool records(RecordedField f) => fields.contains(f);

  Tag? tag(String? id) {
    for (final t in tags) {
      if (t.id == id) return t;
    }
    return null;
  }

  Place? place(String? id) {
    for (final p in places) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// The tag itself, then its parents up to the top.
  List<Tag> lineage(String id) {
    final out = <Tag>[];
    for (var t = tag(id); t != null && !out.contains(t); t = tag(t.parentId)) {
      out.add(t);
    }
    return out;
  }

  bool isUnder(String id, String ancestor) => lineage(id).any((t) => t.id == ancestor);
  String path(String id) => lineage(id).reversed.map((t) => t.name).join(' › ');
  List<Tag> children(String categoryId, String? parentId) =>
      tags.where((t) => t.categoryId == categoryId && t.parentId == parentId).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  List<Tag> descendants(String id) => tags.where((t) => t.id != id && isUnder(t.id, id)).toList();

  /// Tags that amounts are recorded for: those in the first category.
  Iterable<String> countable(Iterable<String> ids) => !records(RecordedField.amounts) || categories.isEmpty
      ? const []
      : ids.where((i) => tag(i)?.categoryId == categories.first.id);
}
