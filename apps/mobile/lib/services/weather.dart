import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/logic.dart';
import '../core/models.dart';

/// Where conditions come from. Only a rounded area and dates are sent.
abstract class WeatherSource {
  Future<List<DayConditions>> forecast(double lat, double lon);

  /// Null when the service has nothing for that time.
  Future<Conditions?> at(double lat, double lon, DateTime when, {required bool hasTime});
}

class Hourly {
  Hourly(Map<String, dynamic> h)
      : time = [for (final t in h['time'] as List) DateTime.parse(t as String)],
        temperature = _numbers(h['temperature_2m']),
        humidity = _numbers(h['relative_humidity_2m']),
        visibility = _numbers(h['visibility']),
        wind = _numbers(h['wind_speed_10m']),
        rain = _numbers(h['precipitation']),
        code = _numbers(h['weather_code']);
  static List<double?> _numbers(Object? l) => [for (final v in (l as List?) ?? []) (v as num?)?.toDouble()];

  final List<DateTime> time;
  final List<double?> temperature, humidity, visibility, wind, rain, code;

  double? _mean(List<double?> a, List<int> at) {
    final v = [for (final i in at) if (i < a.length) ?a[i]];
    return v.isEmpty ? null : v.reduce((x, y) => x + y) / v.length;
  }

  double _tenth(double v) => (v * 10).round() / 10;

  /// Conditions at one hour, or over the daytime when the hour is not known.
  Conditions? read(DateTime when, {required bool hasTime}) {
    final hour = when.minute >= 30 && when.hour < 23 ? when.hour + 1 : when.hour;
    final at = [
      for (final (i, t) in time.indexed)
        if (t.year == when.year && t.month == when.month && t.day == when.day && (hasTime ? t.hour == hour : t.hour >= 9 && t.hour <= 17)) i
    ];
    final t = _mean(temperature, at);
    if (t == null) return null;
    final start = at.first, before = [for (var i = start - 72; i < start; i++) if (i >= 0 && i < rain.length) ?rain[i]];
    final h = _mean(humidity, at), v = _mean(visibility, at), w = _mean(wind, at);
    return Conditions(
      source: ConditionSource.service, weather: _kind(at, w), temperature: t.roundToDouble(),
      rainMm: before.length < 60 ? null : _tenth(before.fold(0, (a, b) => a + b)),
      extra: {
        if (h != null) 'humidity': h.roundToDouble(),
        if (v != null) 'visibility': v >= 10000 ? (v / 1000).roundToDouble() : _tenth(v / 1000),
        if (w != null) 'wind': w.roundToDouble(),
      },
    );
  }

  String? _kind(List<int> at, double? wind) {
    final codes = [for (final i in at) if (i < code.length) ?code[i]?.toInt()];
    if (codes.isEmpty) return null;
    int hours(bool Function(int) f) => codes.where(f).length;
    final need = codes.length == 1 ? 1 : 2;
    bool snow(int c) => c >= 71 && c <= 77 || c == 85 || c == 86;
    if (hours(snow) >= need) return 'Snow';
    if (hours((c) => c >= 51 && !snow(c)) >= need) return 'Rain';
    if (hours((c) => c == 45 || c == 48) * 2 >= codes.length) return 'Fog';
    if ((wind ?? 0) >= 35) return 'Windy';
    return hours((c) => c <= 2) * 2 >= codes.length ? 'Sunny' : 'Cloudy';
  }
}

/// Free for non-commercial use, no key. See https://open-meteo.com/en/terms
class OpenMeteo implements WeatherSource {
  OpenMeteo({http.Client? client, DateTime Function()? clock})
      : _http = client ?? http.Client(),
        _now = clock ?? DateTime.now;
  final http.Client _http;
  final DateTime Function() _now;

  static const _fields = 'temperature_2m,relative_humidity_2m,visibility,wind_speed_10m,weather_code,precipitation';

  /// One decimal is about 10 km.
  static String _area(double v) => v.toStringAsFixed(1);
  static String _day(DateTime d) => d.toIso8601String().substring(0, 10);

  Future<Hourly> _get(String host, String path, double lat, double lon, Map<String, String> more) async {
    final uri = Uri.https(host, path, {'latitude': _area(lat), 'longitude': _area(lon), 'hourly': _fields, 'timezone': 'auto', ...more});
    final r = await _http.get(uri).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw http.ClientException('Weather service answered ${r.statusCode}');
    return Hourly((jsonDecode(r.body) as Map<String, dynamic>)['hourly'] as Map<String, dynamic>);
  }

  @override
  Future<List<DayConditions>> forecast(double lat, double lon) async {
    final h = await _get('api.open-meteo.com', '/v1/forecast', lat, lon, {'past_days': '4', 'forecast_days': '7'});
    final n = _now();
    return [
      for (var i = 0; i < 7; i++)
        if (DateTime(n.year, n.month, n.day + i) case final d)
          if (h.read(d, hasTime: false) case final c?) DayConditions(month: d.month, date: d, conditions: c)
    ];
  }

  @override
  Future<Conditions?> at(double lat, double lon, DateTime when, {required bool hasTime}) async {
    final age = _now().difference(when).inDays;
    if (age < -1) return null;
    final range = {'start_date': _day(DateTime(when.year, when.month, when.day - 4)), 'end_date': _day(when)};
    // The forecast service keeps about three months, and includes visibility.
    final h = age <= 80
        ? await _get('api.open-meteo.com', '/v1/forecast', lat, lon, range)
        : await _get('archive-api.open-meteo.com', '/v1/archive', lat, lon, range);
    return h.read(when, hasTime: hasTime);
  }
}
