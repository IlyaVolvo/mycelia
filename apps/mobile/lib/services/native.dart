import 'dart:async';

import 'package:flutter/services.dart';

enum LocationAccess { notAsked, off, whileUsing, always }

class Position {
  const Position(this.latitude, this.longitude, {this.altitude, this.accuracy});
  final double latitude, longitude;
  final double? altitude, accuracy;
}

/// Location, background alerts and notifications. The iPhone side is in
/// ios/Runner; Android would answer the same calls.
class Native {
  static const _channel = MethodChannel('mycelia/native');
  static const _location = EventChannel('mycelia/location');

  Future<T?> _call<T>(String name, [Object? args]) async {
    try {
      return await _channel.invokeMethod<T>(name, args);
    } on MissingPluginException {
      return null;
    }
  }

  LocationAccess _access(String? s) => LocationAccess.values.firstWhere((v) => v.name == s, orElse: () => LocationAccess.off);

  Future<(LocationAccess, bool)> status() async {
    final m = await _call<Map<Object?, Object?>>('status');
    return (_access(m?['location'] as String?), m?['notifications'] == true);
  }

  Future<LocationAccess> requestWhileUsing() async => _access(await _call<String>('requestWhileUsing'));
  Future<LocationAccess> requestAlways() async => _access(await _call<String>('requestAlways'));
  Future<bool> requestNotifications() async => await _call<bool>('requestNotifications') ?? false;
  Future<void> openSettings() => _call<void>('openSettings');

  /// Replaces the places watched in the background.
  Future<void> setTargets(List<Map<String, Object>> targets) => _call<void>('setTargets', targets);

  /// Replaces the scheduled "good day" notifications.
  Future<void> scheduleDays(List<Map<String, Object>> days) => _call<void>('scheduleDays', days);

  Stream<Position> positions() => _location.receiveBroadcastStream().map((e) {
        final m = e as Map<Object?, Object?>;
        double? d(String k) => (m[k] as num?)?.toDouble();
        return Position(d('lat')!, d('lon')!, altitude: d('altitude'), accuracy: d('accuracy'));
      });

  /// Called with the id of a tapped notification, also when it started the app.
  Future<void> onOpen(void Function(String id) open) async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'opened') open(call.arguments as String);
    });
    if (await _call<String>('takeOpened') case final id?) open(id);
  }
}
