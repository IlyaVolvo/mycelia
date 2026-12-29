import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../core/logic.dart';
import '../core/models.dart';
import 'common.dart';

/// OpenStreetMap's public tiles need an app name and allow light use only.
/// Choose a paid or self-hosted source before a wide release.
const _tiles = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const _client = String.fromEnvironment('MAP_CLIENT', defaultValue: 'app.mycelia.mycelia');

/// Off in tests, which must not use the network.
bool mapTilesEnabled = true;

LatLng at(Place p) => LatLng(p.latitude, p.longitude);

List<Widget> baseLayers() => [
      if (mapTilesEnabled) TileLayer(urlTemplate: _tiles, userAgentPackageName: _client, maxNativeZoom: 19),
    ];

class MapCredit extends StatelessWidget {
  const MapCredit({super.key});
  @override
  Widget build(BuildContext context) => GestureDetector(
      onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright'), mode: LaunchMode.externalApplication),
      child: Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), color: const Color(0xCCFFFFFF), child: const Text('© OpenStreetMap contributors', style: TextStyle(fontSize: 11, color: ink))));
}

class MapPlace {
  MapPlace(this.collection, this.place, this.rules);
  final Collection collection;
  final Place place;
  final List<AlertRule> rules;
  double get radius => rules.isEmpty ? 0 : rules.map((r) => r.radius).reduce((a, b) => a > b ? a : b);
}

/// Pins that would overlap become one group.
List<List<MapPlace>> groupPlaces(List<MapPlace> all, MapCamera camera, {String? selected}) {
  final groups = <(Offset, List<MapPlace>)>[];
  for (final m in all) {
    final o = camera.latLngToScreenOffset(at(m.place));
    final near = m.place.id == selected ? null : groups.where((g) => g.$2.first.place.id != selected && (g.$1 - o).distance < 34).firstOrNull;
    near == null ? groups.add((o, [m])) : near.$2.add(m);
  }
  return [for (final g in groups) g.$2];
}

class PlacePin extends StatelessWidget {
  const PlacePin(this.item, {super.key, this.selected = false, this.onTap});
  final MapPlace item;
  final bool selected;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final p = item.place, size = selected ? 42.0 : 32.0;
    return Tooltip(
        // Touch and hold on a phone, or point with a mouse or trackpad.
        message: p.pinLabel, triggerMode: TooltipTriggerMode.longPress, preferBelow: false, verticalOffset: 26,
        child: Semantics(
            button: true, label: p.name,
            child: GestureDetector(
                behavior: HitTestBehavior.opaque, onTap: onTap,
                child: Stack(alignment: Alignment.center, children: [
                  Container(
                      width: size, height: size,
                      decoration: BoxDecoration(color: p.muted ? const Color(0xFF7B8A87) : Color(item.collection.color), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2), boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 4, offset: Offset(0, 2))]),
                      child: Icon(collectionIcon(item.collection.icon), color: Colors.white, size: size * .55)),
                  if (item.rules.isNotEmpty) const Positioned(right: 2, top: 2, child: _AlertDot()),
                ]))));
  }
}

class GroupPin extends StatelessWidget {
  const GroupPin(this.items, {super.key, this.onTap});
  final List<MapPlace> items;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final one = items.every((m) => m.collection.id == items.first.collection.id);
    final names = items.take(3).map((m) => m.place.pinLabel).join(', ');
    return Tooltip(
        message: items.length > 3 ? '$names and ${items.length - 3} more' : names, triggerMode: TooltipTriggerMode.longPress, preferBelow: false, verticalOffset: 26,
        child: Semantics(
            button: true, label: '${items.length} places, zoom in',
            child: GestureDetector(
                behavior: HitTestBehavior.opaque, onTap: onTap,
                child: Stack(alignment: Alignment.center, children: [
                  Container(
                      width: 40, height: 40, alignment: Alignment.center,
                      decoration: BoxDecoration(color: one ? Color(items.first.collection.color) : ink, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2), boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 4, offset: Offset(0, 2))]),
                      child: ExcludeSemantics(child: Text('${items.length}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)))),
                  if (items.any((m) => m.rules.isNotEmpty)) const Positioned(right: 2, top: 2, child: _AlertDot()),
                ]))));
  }
}

class _AlertDot extends StatelessWidget {
  const _AlertDot();
  @override
  Widget build(BuildContext context) => Container(width: 13, height: 13, decoration: BoxDecoration(color: orange, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)));
}

Marker hereMarker(AppState app) => Marker(
    point: LatLng(app.here!.latitude, app.here!.longitude), width: 22, height: 22,
    child: Semantics(label: 'You are here', child: Container(decoration: BoxDecoration(color: const Color(0xFF1A73E8), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3), boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 4)]))));

/// A still map of one place, or of a rule's places with their distances.
class MiniMap extends StatelessWidget {
  const MiniMap({super.key, required this.places, this.radius = 0, this.height = 170, this.color});
  final List<(double, double)> places;
  final double radius, height;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary, points = [for (final p in places) LatLng(p.$1, p.$2)];
    final camera = points.length > 1 && points.toSet().length > 1 ? CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(44), maxZoom: 15) : null;
    return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
            height: height,
            child: FlutterMap(
                key: ValueKey(places.join()),
                options: MapOptions(backgroundColor: const Color(0xFFDDE7D6), initialCenter: points.firstOrNull ?? const LatLng(45, -90), initialZoom: 14, initialCameraFit: camera, interactionOptions: const InteractionOptions(flags: InteractiveFlag.none)),
                children: [
                  ...baseLayers(),
                  if (radius > 0) CircleLayer(circles: [for (final p in points) CircleMarker(point: p, radius: radius, useRadiusInMeter: true, color: c.withValues(alpha: .13), borderColor: c, borderStrokeWidth: 1.5)]),
                  MarkerLayer(markers: [for (final p in points) Marker(point: p, width: 24, height: 24, child: Container(decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2))))]),
                  const Align(alignment: Alignment.bottomRight, child: MapCredit()),
                ])));
  }
}

/// Choose a spot. The pin stays in the middle and the map moves under it.
class PinPage extends StatefulWidget {
  const PinPage({super.key, this.start});
  final LatLng? start;
  @override
  State<PinPage> createState() => _PinPageState();
}

class _PinPageState extends State<PinPage> {
  final _map = MapController();
  LatLng? _center;
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), here = app.here;
    final start = widget.start ?? (here == null ? null : LatLng(here.latitude, here.longitude));
    final p = _center ?? start;
    return Scaffold(
        appBar: AppBar(leadingWidth: 90, leading: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')), title: const Text('Place the pin')),
        body: Column(children: [
          Expanded(
              child: Stack(alignment: Alignment.center, children: [
            FlutterMap(
                mapController: _map,
                options: MapOptions(
                    backgroundColor: const Color(0xFFDDE7D6), initialCenter: start ?? const LatLng(40, -95), initialZoom: start == null ? 4 : 15, maxZoom: 19, interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                    onTap: (_, point) => _map.move(point, _map.camera.zoom),
                    onPositionChanged: (camera, _) => WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() => _center = camera.center) : null)),
                children: [...baseLayers(), if (here != null) MarkerLayer(markers: [hereMarker(app)]), const Align(alignment: Alignment.bottomRight, child: MapCredit())]),
            IgnorePointer(child: Transform.translate(offset: const Offset(0, -22), child: Icon(Icons.location_on, size: 48, color: Theme.of(context).colorScheme.primary))),
          ])),
          SafeArea(
              top: false,
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(here == null || p == null ? 'Move the map under the pin' : '${distanceText(distance(here.latitude, here.longitude, p.latitude, p.longitude))} from you', style: const TextStyle(fontWeight: FontWeight.w600)),
                    const Note('Drag the map, or tap a spot.'),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: p == null || (start == null && _map.camera.zoom < 8) ? null : () => Navigator.pop(context, p), child: const Text('Use this spot')),
                  ]))),
        ]));
  }
}

/// Opens the phone's map app.
Future<void> openDirections(BuildContext context, Place p) async {
  final ok = await launchUrl(Uri.https('maps.apple.com', '/', {'daddr': '${p.latitude},${p.longitude}', 'q': p.name}), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) toast(context, 'The maps app could not be opened');
}
