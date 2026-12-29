import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app_state.dart';
import '../core/logic.dart';
import '../core/models.dart';
import 'alerts.dart';
import 'common.dart';
import 'explore.dart';
import 'map.dart';
import 'place.dart';
import 'tags.dart';
import 'visit.dart';

/// Lets other screens move the map and open a place on it.
class MapFocus extends ChangeNotifier {
  (Collection, String)? place;
  void showPlace(Collection c, String id) {
    place = (c, id);
    notifyListeners();
  }

  /// Fit the places that pass the current filter.
  void showFiltered() {
    place = null;
    notifyListeners();
  }
}

class MapTab extends StatefulWidget {
  const MapTab(this.focus, {super.key, required this.openAlerts});
  final MapFocus focus;
  final VoidCallback openAlerts;
  @override
  State<MapTab> createState() => _MapTabState();
}

class _MapTabState extends State<MapTab> {
  final _map = MapController();
  final _search = TextEditingController();
  (Collection, String)? _selected;
  bool _ready = false, _centered = false;

  @override
  void initState() {
    super.initState();
    widget.focus.addListener(_focus);
  }

  @override
  void dispose() {
    widget.focus.removeListener(_focus);
    _search.dispose();
    super.dispose();
  }

  void _focus() {
    if (!_ready) return;
    final f = widget.focus.place, p = f?.$1.place(f.$2);
    setState(() => _selected = p == null ? null : f);
    if (p != null) {
      _search.clear();
      // A little above the middle, clear of the preview.
      _map.move(at(p), 15, offset: const Offset(0, -110));
    } else {
      _fit();
    }
  }

  List<MapPlace> _visible(AppState app) => [
        for (final c in app.active)
          for (final p in c.places)
            if (matchesFilter(c, p, c.filter, query: _search.text, now: app.now())) MapPlace(c, p, rulesFor(c, p))
      ];

  void _fit() {
    final app = AppScope.read(context), points = [for (final m in _visible(app)) at(m.place)];
    if (points.isEmpty) return;
    if (points.toSet().length == 1) {
      _map.move(points.first, 15);
    } else {
      _map.fitCamera(CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.fromLTRB(50, 170, 50, 170), maxZoom: 16));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), here = app.here, items = _visible(app);
    final all = [for (final c in app.active) ...c.places].length, filters = app.active.fold(0, (n, c) => n + c.filter.count);
    final sel = _selected != null && _selected!.$1.active ? _selected!.$1.place(_selected!.$2) : null, exploring = app.explorationId != null;
    // Go to the user once, when the position is first known.
    if (here != null && !_centered && _ready) {
      _centered = true;
      if (_selected == null) WidgetsBinding.instance.addPostFrameCallback((_) => _map.move(LatLng(here.latitude, here.longitude), 14));
    }
    return Stack(children: [
      FlutterMap(
          mapController: _map,
          options: MapOptions(
              backgroundColor: const Color(0xFFDDE7D6), maxZoom: 19, minZoom: 2,
              initialCenter: here != null ? LatLng(here.latitude, here.longitude) : (items.isEmpty ? const LatLng(40, -95) : at(items.first.place)), initialZoom: here == null && items.isEmpty ? 4 : 14,
              interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
              onMapReady: () {
                _ready = true;
                if (widget.focus.place != null) WidgetsBinding.instance.addPostFrameCallback((_) => _focus());
              },
              onTap: (_, _) => setState(() => _selected = null)),
          children: [
            ...baseLayers(),
            CircleLayer(circles: [for (final m in items) if (m.radius > 0) CircleMarker(point: at(m.place), radius: m.radius, useRadiusInMeter: true, color: Color(m.collection.color).withValues(alpha: .1), borderColor: Color(m.collection.color), borderStrokeWidth: 1.5)]),
            if (here != null) MarkerLayer(markers: [hereMarker(app)]),
            Builder(builder: (context) {
              final groups = groupPlaces(items, MapCamera.of(context), selected: sel?.id);
              return MarkerLayer(markers: [
                for (final g in groups)
                  Marker(
                      key: ValueKey(g.first.place.id), point: at(g.first.place), width: 48, height: 48,
                      child: g.length == 1
                          ? PlacePin(g.first, selected: g.first.place.id == sel?.id, onTap: () => setState(() => _selected = (g.first.collection, g.first.place.id)))
                          : GroupPin(g, onTap: () {
                              final points = [for (final m in g) at(m.place)];
                              // Places at the same spot cannot be separated by zooming.
                              if (points.toSet().length == 1 || _map.camera.zoom >= 18) {
                                openSheet<void>(context, (sheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                      SheetTitle(count(g.length, 'place')),
                                      Rows([for (final m in g) PlaceTile(m.collection, m.place, onTap: () { Navigator.pop(sheet); setState(() => _selected = (m.collection, m.place.id)); })]),
                                    ]));
                              } else {
                                _map.fitCamera(CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(90), maxZoom: 18));
                              }
                            })),
              ]);
            }),
          ]),
      SafeArea(
          child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  _ActiveButton(app),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Material(
                          elevation: 2, borderRadius: BorderRadius.circular(14),
                          child: TextField(
                              controller: _search, onChanged: (_) => setState(() {}), textInputAction: TextInputAction.search,
                              decoration: InputDecoration(
                                  hintText: 'Search places, tags', prefixIcon: const Icon(Icons.search), border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none,
                                  suffixIcon: _search.text.isEmpty ? null : IconButton(tooltip: 'Clear search', icon: const Icon(Icons.close), onPressed: () => setState(_search.clear)))))),
                ]),
                const SizedBox(height: 6),
                SizedBox(height: 22 + MediaQuery.textScalerOf(context).scale(22), child: ListView(scrollDirection: Axis.horizontal, children: _chips(app, filters))),
              ]))),
      SafeArea(
          child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (sel == null)
                      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        if (!exploring && app.active.isNotEmpty) FloatingActionButton.extended(heroTag: 'explore', backgroundColor: Colors.white, foregroundColor: teal, elevation: 2, onPressed: () => startExploring(context), icon: const Icon(Icons.explore_outlined), label: const Text('Explore')),
                        const Spacer(),
                        Column(children: [
                          FloatingActionButton.small(heroTag: 'here', tooltip: 'Center on me', backgroundColor: Colors.white, foregroundColor: teal, elevation: 2, onPressed: here == null ? () => askLocation(context) : () => _map.move(LatLng(here.latitude, here.longitude), 15), child: Icon(here == null ? Icons.location_disabled : Icons.my_location)),
                          const SizedBox(height: 10),
                          FloatingActionButton(heroTag: 'add', tooltip: 'Add a place', backgroundColor: orange, foregroundColor: ink, elevation: 2, onPressed: () => addPlace(context), child: const Icon(Icons.add, size: 30)),
                        ]),
                      ]),
                    const SizedBox(height: 10),
                    if (sel != null) _Preview(_selected!.$1, sel, onClose: () => setState(() => _selected = null))
                    else if (exploring) const ExploringCard()
                    else _status(context, app, all, items.length, filters),
                    const SizedBox(height: 4),
                    const Align(alignment: Alignment.centerRight, child: MapCredit()),
                  ])))),
    ]);
  }

  List<Widget> _chips(AppState app, int filters) {
    final saved = [for (final c in app.active) for (final f in c.savedFilters) (c, f)];
    return [
      Padding(padding: const EdgeInsets.only(right: 8), child: Pick(filters == 0 ? 'Filter' : 'Filter · $filters', icon: Icons.tune, selected: filters > 0, onTap: () => openPage<void>(context, FilterPage(query: _search.text)).then((_) => mounted ? setState(() {}) : null))),
      if (filters == 0)
        for (final (c, f) in saved)
          Padding(padding: const EdgeInsets.only(right: 8), child: Pick(f.name, icon: collectionIcon(c.icon), selected: false, onTap: () { c.filter = f.filter.copy(); app.touch(); _fit(); }))
      else
        Padding(padding: const EdgeInsets.only(right: 8), child: Pick('Clear', icon: Icons.close, selected: false, onTap: () => _clear(app))),
    ];
  }

  void _clear(AppState app) {
    for (final c in app.collections) {
      c.filter = PlaceFilter();
    }
    _search.clear();
    app.touch();
  }

  /// The most useful thing to say at the bottom of the map.
  Widget _status(BuildContext context, AppState app, int all, int shown, int filters) {
    Widget card(String title, String text, {String? action, VoidCallback? onTap}) => Material(
        color: Colors.white, elevation: 2, borderRadius: BorderRadius.circular(16),
        child: ListTile(title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)), subtitle: Text(text), trailing: action == null ? (onTap == null ? null : const Icon(Icons.chevron_right)) : TextButton(onPressed: onTap, child: Text(action)), onTap: onTap));
    if (app.active.isEmpty) return card('No collection is active', 'Turn one on to see its places.', action: 'Choose', onTap: () => chooseActive(context));
    if (all == 0) return card('No places yet', 'Add one with +, or import a file from the Library.');
    if (shown == 0) return card('No places match', 'Try fewer filters or another search.', action: 'Clear', onTap: () => _clear(app));
    if (app.here == null) return card('Location is off', 'The map works, without distances or alerts.', action: 'Fix', onTap: () => askLocation(context));
    final near = app.nearby;
    if (near.isEmpty) return const SizedBox();
    return card('${count(near.length, 'match', 'matches')} nearby', '${near.first.place.name}, ${awayText(app, near.first.place)}', onTap: widget.openAlerts);
  }
}

class _ActiveButton extends StatelessWidget {
  const _ActiveButton(this.app);
  final AppState app;
  @override
  Widget build(BuildContext context) => Material(
      elevation: 2, color: Colors.white, borderRadius: BorderRadius.circular(14),
      child: InkWell(
          borderRadius: BorderRadius.circular(14), onTap: () => chooseActive(context),
          child: Semantics(
              button: true, label: 'Active collections: ${app.active.isEmpty ? 'none' : app.active.map((c) => c.name).join(', ')}. Change',
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
                  child: Row(children: [
                    if (app.active.isEmpty) const Text('None'),
                    for (final c in app.active.take(3)) Padding(padding: const EdgeInsets.only(right: 3), child: CollectionTile(c, size: 30)),
                    const Icon(Icons.expand_more, size: 20),
                  ])))));
}

Future<void> chooseActive(BuildContext context) => openSheet<void>(context, (context) {
      final app = AppScope.of(context);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SheetTitle('Active collections'),
        const Note('Active collections show on the map and send alerts. The others stay on this phone, hidden and silent.'),
        const SizedBox(height: 12),
        Rows([for (final c in app.collections) SwitchListTile.adaptive(secondary: CollectionTile(c), title: Text(c.name), subtitle: Text(count(c.places.length, 'place')), value: c.active, onChanged: (on) => app.setActive(c, on))]),
      ]);
    });

class _Preview extends StatelessWidget {
  const _Preview(this.collection, this.place, {required this.onClose});
  final Collection collection;
  final Place place;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), last = place.newestVisits.firstOrNull;
    return CollectionTheme(
        collection,
        child: Material(
            color: Colors.white, elevation: 4, borderRadius: BorderRadius.circular(20),
            child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Expanded(child: BigTitle(place.name, size: 20)), IconButton(tooltip: 'Close', onPressed: onClose, icon: const Icon(Icons.close))]),
                  if (app.active.length > 1) OwnerLine(collection),
                  Note('${awayText(app, place)}${last == null ? '' : '\n${dateText(last)}: ${visitText(collection, last)}'}'),
                  if (place.notes.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6, right: 8), child: Text(place.notes, maxLines: 2, overflow: TextOverflow.ellipsis)),
                  const SizedBox(height: 10),
                  TagChips(collection, place.tags),
                  const SizedBox(height: 12),
                  Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Row(children: [
                        Expanded(child: FilledButton(onPressed: () => logVisit(context, collection, place), child: const Text('Log visit'))),
                        const SizedBox(width: 10),
                        Expanded(child: SoftButton('Details', onPressed: () => openPage<void>(context, PlacePage(collection, place.id)))),
                      ])),
                ]))));
  }
}

/// Filters one collection at a time; a filter never reaches into another one.
class FilterPage extends StatefulWidget {
  const FilterPage({super.key, this.query = ''});
  final String query;
  @override
  State<FilterPage> createState() => _FilterPageState();
}

class _FilterPageState extends State<FilterPage> {
  Collection? _chosen;
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), c = _chosen != null && _chosen!.active ? _chosen! : app.active.firstOrNull;
    if (c == null) return const DetailPage(title: 'Filter', children: [Note('No collection is active.')]);
    final f = c.filter, n = c.places.where((p) => matchesFilter(c, p, f, query: widget.query, now: app.now())).length;
    void change(void Function() x) => setState(x);
    void toggle(Set<String> s, String v) => change(() => s.remove(v) ? null : s.add(v));
    return CollectionTheme(
        c,
        child: Scaffold(
            appBar: AppBar(title: const Text('Filter places'), actions: [TextButton(onPressed: f.count == 0 ? null : () => change(() => c.filter = PlaceFilter()), child: const Text('Clear'))]),
            body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
              if (app.active.length > 1) Picks([for (final x in app.active) Pick(x.name, icon: collectionIcon(x.icon), selected: x == c, onTap: () => change(() => _chosen = x))]),
              TagCheckTree(key: ValueKey(c.id), collection: c, selected: f.tags, includesUnder: true, onChanged: () => change(() {})),
              if (c.places.any((p) => p.visits.isNotEmpty)) ...[
                const Heading('Visited'),
                Picks([for (final e in dateBands.entries) Pick(e.value, selected: f.dates == e.key, onTap: () => change(() => f.dates = f.dates == e.key ? null : e.key))]),
              ],
              if (c.records(RecordedField.weather)) ...[const Heading('Weather of a visit'), Picks([for (final w in weatherKinds) Pick(w, selected: f.weather.contains(w), onTap: () => toggle(f.weather, w))])],
              if (c.records(RecordedField.temperature)) ...[
                const Heading('Temperature of a visit'),
                Picks([for (final e in temperatureBands.entries) Pick(e.value, selected: f.temperature == e.key, onTap: () => change(() => f.temperature = f.temperature == e.key ? null : e.key))]),
              ],
              if (c.records(RecordedField.terrain)) ...[const Heading('Terrain'), Picks([for (final t in terrainKinds) Pick(t, selected: f.terrain.contains(t), onTap: () => toggle(f.terrain, t))])],
              if (f.count > 0) ...[
                const SizedBox(height: 20),
                SoftButton('Save this filter', onPressed: () {
                  c.savedFilters.add(SavedFilter(id: newId(), name: _name(c, f), filter: f.copy()));
                  app.saveSetup(c);
                  toast(context, 'Filter saved. It shows on the map when no filter is on.');
                }),
                const SizedBox(height: 8),
                if (f.tags.isNotEmpty) SoftButton('Create an alert from these tags', onPressed: () => openPage<void>(context, RuleForm(collection: c, tags: f.tags))),
              ],
              if (c.savedFilters.isNotEmpty) ...[
                const Heading('Saved filters'),
                Rows([for (final s in c.savedFilters) ListTile(title: Text(s.name), onTap: () => change(() => c.filter = s.filter.copy()), trailing: IconButton(tooltip: 'Delete ${s.name}', icon: const Icon(Icons.close), onPressed: () { c.savedFilters.remove(s); app.saveSetup(c); }))]),
              ],
            ]),
            bottomNavigationBar: SafeArea(
                minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(onPressed: () { Navigator.pop(context); app.touch(); }, child: Text('Show ${count(n, 'place')}')))));
  }

  String _name(Collection c, PlaceFilter f) => [
        ...f.tags.map((t) => c.tag(t)?.name).nonNulls, ?dateBands[f.dates], ...f.weather, ...f.terrain, ?temperatureBands[f.temperature]
      ].join(', ');
}
