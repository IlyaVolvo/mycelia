import 'dart:io';

import 'package:exif/exif.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../core/logic.dart';
import '../core/models.dart';
import 'alerts.dart';
import 'common.dart';
import 'map.dart';
import 'tags.dart';
import 'visit.dart';

class PlaceTile extends StatelessWidget {
  const PlaceTile(this.collection, this.place, {super.key, this.subtitle, this.trailing, this.onTap});
  final Collection collection;
  final Place place;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListTile(
        leading: CollectionTile(collection, size: 32), title: Text(place.name),
        subtitle: Text(subtitle ?? '${awayText(app, place)} · ${place.tags.map((t) => collection.tag(t)?.name).nonNulls.join(', ')}'),
        trailing: trailing ?? const Icon(Icons.chevron_right),
        onTap: onTap ?? () => openPage<void>(context, PlacePage(collection, place.id)));
  }
}

class PlacePage extends StatelessWidget {
  const PlacePage(this.collection, this.placeId, {super.key});
  final Collection collection;
  final String placeId;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), c = collection, p = c.place(placeId);
    if (p == null) return const Scaffold();
    final visits = p.newestVisits, past = pastResults(c, p, null);
    final photos = [for (final v in visits) for (final f in v.photos) (v, f)];
    final rules = c.rules.where((r) => r.tags.isNotEmpty && matchesTags(c, p.tags, r.tags)).toList();
    return DetailPage(collection: c, action: 'Edit', onAction: () => openPage<void>(context, PlaceForm(c, p)), children: [
      SizedBox(
          height: 190,
          child: p.photo != null ? ClipRRect(borderRadius: BorderRadius.circular(16), child: PhotoView(app.photoFile(c, p.photo!), width: 400)) : MiniMap(height: 190, places: [(p.latitude, p.longitude)], color: Color(c.color))),
      const SizedBox(height: 14),
      BigTitle(p.name),
      OwnerLine(c),
      const SizedBox(height: 6),
      if (p.label.isNotEmpty) Note(p.label),
      Note(awayText(app, p)),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: FilledButton(onPressed: () => openDirections(context, p), child: const Text('Directions'))),
        const SizedBox(width: 10),
        Expanded(child: SoftButton('Log visit', onPressed: () => logVisit(context, c, p))),
      ]),
      Heading('Description', action: p.notes.isEmpty ? 'Add' : 'Edit', onAction: () => openPage<void>(context, PlaceForm(c, p))),
      if (p.notes.isEmpty) const Note('Nothing written yet') else SelectableText(p.notes, style: const TextStyle(height: 1.45)),
      Heading('Tags', action: 'Change', onAction: () async {
        final chosen = {...p.tags};
        await pickTags(context, c, chosen);
        if (chosen.isEmpty) {
          if (context.mounted) toast(context, 'A place needs at least one tag');
          return;
        }
        p.tags
          ..clear()
          ..addAll(chosen);
        app.savePlace(c, p);
      }),
      TagChips(c, p.tags, full: true),
      if (photos.isNotEmpty) ...[
        const Heading('Photos from visits'),
        SizedBox(
            height: 100 + MediaQuery.textScalerOf(context).scale(18),
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final (v, f) in photos)
                Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Semantics(
                        button: true,
                        child: GestureDetector(
                            onTap: () => openSheet<void>(context, (sheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                  SheetTitle(dateText(v)),
                                  ClipRRect(borderRadius: BorderRadius.circular(16), child: SizedBox(height: 380, child: PhotoView(app.photoFile(c, f), fit: BoxFit.contain))),
                                  const SizedBox(height: 12),
                                  Text(visitText(c, v)),
                                  if (v.notes.isNotEmpty) Note(v.notes),
                                  const SizedBox(height: 12),
                                  SoftButton('Open this visit', onPressed: () {
                                    Navigator.pop(sheet);
                                    openPage<void>(context, VisitForm(c, p, v));
                                  }),
                                ]), collection: c),
                            child: Column(children: [
                              ClipRRect(borderRadius: BorderRadius.circular(14), child: SizedBox(width: 92, height: 92, child: PhotoView(app.photoFile(c, f), width: 92))),
                              const SizedBox(height: 4),
                              Text(dateText(v), style: const TextStyle(fontSize: 12, color: muted)),
                            ]))))
            ])),
      ],
      Heading('Visits${past == null ? '' : ' · found on ${past.found} of ${past.visits}'}', action: 'Add', onAction: () {
        final v = app.newVisit(c);
        openPage<void>(context, VisitForm(c, p, v, isNew: true));
      }),
      Rows([
        if (visits.isEmpty) const ListTile(title: Text('No visits yet'), subtitle: Text('Log one on the spot, or add a past one')),
        for (final v in visits)
          ListTile(
              title: Text(dateText(v)),
              subtitle: Text([visitText(c, v), if (v.notes.isNotEmpty) v.notes, if (v.needsDetails) 'Details to add'].join('\n'), maxLines: 4, overflow: TextOverflow.ellipsis),
              trailing: const Icon(Icons.chevron_right), onTap: () => openPage<void>(context, VisitForm(c, p, v))),
      ]),
      if (c.records(RecordedField.terrain) || c.records(RecordedField.gps)) ...[
        const Heading('About this spot'),
        Rows([
          if (c.records(RecordedField.terrain))
            ListTile(title: const Text('Terrain'), trailing: Text(p.terrain ?? 'Not recorded', style: const TextStyle(fontSize: 15)), onTap: () => openPage<void>(context, PlaceForm(c, p))),
          if (c.records(RecordedField.gps)) ...[
            ListTile(title: const Text('Altitude'), trailing: Text(p.altitude == null ? 'Not recorded' : '${p.altitude!.round()} m', style: const TextStyle(fontSize: 15))),
            ListTile(title: const Text('GPS accuracy'), trailing: Text(p.accuracy == null ? 'Not recorded' : 'About ${p.accuracy!.round()} m', style: const TextStyle(fontSize: 15))),
          ],
        ]),
      ],
      const Heading('Alerts'),
      Rows([
        if (rules.isEmpty) const ListTile(title: Text('No rule matches these tags')),
        for (final r in rules)
          ListTile(title: Text(r.name), subtitle: Text('Within ${distanceText(r.radius)}${r.enabled ? '' : ' · off'}'), trailing: const Icon(Icons.chevron_right), onTap: () => openPage<void>(context, RuleForm(collection: c, rule: r))),
        SwitchListTile.adaptive(
            title: const Text('Mute this place'), subtitle: const Text('Never alert, even if a rule matches'), value: p.muted,
            onChanged: (on) {
              p.muted = on;
              app.savePlace(c, p);
            }),
      ]),
      const SizedBox(height: 24),
      SoftButton('Delete place', color: danger, onPressed: () async {
        if (!await confirm(context, 'Delete ${p.name}?', p.visits.isEmpty ? 'This cannot be undone.' : 'Its ${count(p.visits.length, 'visit')} and photos in this app are deleted too. This cannot be undone.', 'Delete')) return;
        if (context.mounted) Navigator.pop(context);
        app.deletePlace(c, p);
      }),
    ]);
  }
}

/// Where a new place comes from: here, a pin, or a photo.
Future<void> addPlace(BuildContext context) async {
  final app = AppScope.read(context);
  final c = app.active.firstOrNull ?? app.collections.first;
  final way = await openSheet<String>(context, (context) {
    final here = AppScope.of(context).here;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SheetTitle('Add a place', action: 'Cancel'),
      const SizedBox(height: 8),
      Rows([
        ListTile(enabled: here != null, leading: const Icon(Icons.my_location), title: const Text('Where I am now'), subtitle: Text(here == null ? 'Turn on location to use this' : 'Accurate to about ${(here.accuracy ?? 0).round()} m'), onTap: () => Navigator.pop(context, 'gps')),
        ListTile(leading: const Icon(Icons.location_on_outlined), title: const Text('Pin on the map'), subtitle: const Text('Choose any spot'), onTap: () => Navigator.pop(context, 'tap')),
        ListTile(leading: const Icon(Icons.photo_outlined), title: const Text('From a photo'), subtitle: const Text('Uses the location saved in the photo'), onTap: () => Navigator.pop(context, 'exif')),
      ]),
    ]);
  });
  if (way == null || !context.mounted) return;
  Place place(double lat, double lon) => Place(id: newId(), name: '', latitude: lat, longitude: lon, source: way);
  switch (way) {
    case 'gps':
      final h = app.here;
      if (h == null) return;
      await openPage<void>(context, PlaceForm(c, place(h.latitude, h.longitude)..altitude = h.altitude..accuracy = h.accuracy, isNew: true, here: true, at: app.now()));
    case 'tap':
      final at = await openPage<LatLng>(context, const PinPage());
      if (at != null && context.mounted) await openPage<void>(context, PlaceForm(c, place(at.latitude, at.longitude), isNew: true, at: app.now()));
    case 'exif':
      final XFile? f;
      try {
        // Full size, so that the saved location is kept.
        f = await ImagePicker().pickImage(source: ImageSource.gallery);
      } catch (_) {
        if (context.mounted) toast(context, 'Your photos could not be opened. Check access in Settings.');
        return;
      }
      if (f == null) return;
      final info = await readPhoto(File(f.path));
      if (!context.mounted) return;
      var at = info.at;
      if (at == null) {
        toast(context, 'This photo has no saved location. Place the pin yourself.');
        at = await openPage<LatLng>(context, const PinPage());
      }
      if (at == null || !context.mounted) return;
      final p = place(at.latitude, at.longitude)..altitude = info.altitude;
      await openPage<void>(context, PlaceForm(c, p, isNew: true, here: true, photo: f.path, at: info.taken ?? app.now()));
  }
}

class PhotoInfo {
  const PhotoInfo({this.at, this.altitude, this.taken});
  final LatLng? at;
  final double? altitude;
  final DateTime? taken;
}

Future<PhotoInfo> readPhoto(File f) async {
  try {
    final tags = await readExifFromFile(f);
    List<double>? numbers(String k) => tags[k]?.values.toList().whereType<Ratio>().map((r) => r.denominator == 0 ? double.nan : r.numerator / r.denominator).toList();
    double? degrees(String k, String negative) {
      final v = numbers('GPS $k');
      if (v == null || v.isEmpty || v.any((x) => x.isNaN)) return null;
      final d = v[0] + (v.length > 1 ? v[1] / 60 : 0) + (v.length > 2 ? v[2] / 3600 : 0);
      return tags['GPS ${k}Ref']?.printable.trim().toUpperCase() == negative ? -d : d;
    }

    final lat = degrees('GPSLatitude', 'S'), lon = degrees('GPSLongitude', 'W'), alt = numbers('GPS GPSAltitude')?.firstOrNull;
    final d = RegExp(r'^(\d{4}):(\d\d):(\d\d) (\d\d):(\d\d)').firstMatch(tags['EXIF DateTimeOriginal']?.printable ?? '');
    return PhotoInfo(
        at: lat == null || lon == null || lat.abs() > 90 || lon.abs() > 180 || (lat == 0 && lon == 0) ? null : LatLng(lat, lon),
        altitude: alt == null || alt.isNaN ? null : alt,
        taken: d == null ? null : DateTime(int.parse(d[1]!), int.parse(d[2]!), int.parse(d[3]!), int.parse(d[4]!), int.parse(d[5]!)));
  } catch (_) {
    return const PhotoInfo();
  }
}

class PlaceForm extends StatefulWidget {
  const PlaceForm(this.collection, this.place, {super.key, this.isNew = false, this.here = false, this.at, this.photo});
  final Collection collection;
  final Place place;
  final bool isNew, here;

  /// When the first visit was, for a new place.
  final DateTime? at;

  /// A picked photo that is not in the collection's folder yet.
  final String? photo;
  @override
  State<PlaceForm> createState() => _PlaceFormState();
}

class _PlaceFormState extends State<PlaceForm> {
  late Collection c = widget.collection;
  late final Place p = widget.place.copy();
  late bool _visit = widget.here;
  late String? _picked = widget.photo;
  final Map<String, int> _amounts = {};
  bool _saving = false;

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final app = AppScope.read(context);
    p.name = p.name.trim();
    p.label = p.label.trim();
    p.notes = p.notes.trim();
    if (!c.records(RecordedField.terrain)) p.terrain = null;
    if (!c.records(RecordedField.gps)) p.altitude = p.accuracy = null;
    if (_picked != null) {
      try {
        p.photo = await app.addPhoto(c, _picked!);
      } catch (_) {
        if (mounted) toast(context, 'The photo could not be saved');
      }
    }
    if (widget.isNew && _visit) {
      final v = app.newVisit(c)..date = widget.at ?? app.now();
      v.amounts.addAll({for (final e in _amounts.entries) if (p.tags.contains(e.key)) e.key: e.value});
      app.saveVisit(c, p, v, quick: true);
    } else {
      app.savePlace(c, p);
    }
    if (!mounted) return;
    Navigator.pop(context);
    toast(context, widget.isNew ? 'Place saved' : 'Place updated');
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), counted = c.countable(p.tags).toList();
    final near = widget.isNew ? c.places.where((x) => distance(x.latitude, x.longitude, p.latitude, p.longitude) < 25).firstOrNull : null;
    return FormPage(title: widget.isNew ? 'New place' : 'Edit place', collection: c, onSave: p.name.trim().isEmpty || p.tags.isEmpty || _saving ? null : _save, children: [
      if (widget.isNew && app.collections.length > 1) ...[
        const Heading('Collection'),
        Picks([
          for (final x in app.collections)
            if (x.active || x == c) Pick(x.name, icon: collectionIcon(x.icon), selected: x == c, onTap: () => setState(() {
              // Collections share nothing, so tags cannot follow.
              if (x != c) p.tags.clear();
              c = x;
            }))
        ]),
      ] else OwnerLine(c),
      if (near != null) Padding(padding: const EdgeInsets.only(top: 12), child: Banner2('${near.name} is already here', 'You can log a visit there instead of adding a new place.', action: 'Open ${near.name}', onAction: () => Navigator.pushReplacement(context, MaterialPageRoute<void>(builder: (_) => PlacePage(c, near.id))))),
      Field(label: 'Name', hint: 'Place name', value: p.name, onChanged: (s) => setState(() => p.name = s)),
      Field(label: 'Label (optional)', hint: 'Shown when you hold the pin', maxLength: 60, value: p.label, onChanged: (s) => p.label = s),
      const SizedBox(height: 6),
      const Note('Touch and hold a pin to see its label. Without one, the name is shown.'),
      const Heading('Tags'),
      if (p.tags.isNotEmpty) ...[TagChips(c, p.tags, full: true), const SizedBox(height: 10)],
      SoftButton(p.tags.isEmpty ? 'Add tags' : 'Change tags', onPressed: () async {
        await pickTags(context, c, p.tags);
        setState(() {});
      }),
      if (p.tags.isEmpty) const Padding(padding: EdgeInsets.only(top: 6), child: Note('Add at least one tag to save.')),
      if (widget.isNew) ...[
        const SizedBox(height: 18),
        Rows([SwitchListTile.adaptive(title: const Text('I was here'), subtitle: Text(app.wantsWeather(c) ? 'Adds the first visit, with its weather' : 'Adds the first visit'), value: _visit, onChanged: (on) => setState(() => _visit = on))]),
        if (_visit && counted.isNotEmpty) ...[const Heading('How much did you find?'), Amounts(c, counted, _amounts, () => setState(() {}))],
      ],
      if (c.records(RecordedField.terrain)) ...[
        const Heading('Terrain (optional)'),
        Picks([for (final t in terrainKinds) Pick(t, selected: p.terrain == t, onTap: () => setState(() => p.terrain = p.terrain == t ? null : t))]),
      ],
      Field(label: 'Description (optional)', hint: 'How to find it, what you saw, what to bring', lines: 4, value: p.notes, onChanged: (s) => p.notes = s),
      Heading('Location', action: 'Move', onAction: () async {
        final at = await openPage<LatLng>(context, PinPage(start: LatLng(p.latitude, p.longitude)));
        if (at == null) return;
        setState(() {
          p
            ..latitude = at.latitude
            ..longitude = at.longitude
            ..source = 'tap'
            ..altitude = null
            ..accuracy = null;
        });
      }),
      MiniMap(height: 140, places: [(p.latitude, p.longitude)]),
      const Heading('Photo of the place (optional)'),
      if (_picked != null || p.photo != null) ...[
        SizedBox(height: 160, child: ClipRRect(borderRadius: BorderRadius.circular(16), child: PhotoView(_picked != null ? File(_picked!) : app.photoFile(c, p.photo!), width: 400))),
        const SizedBox(height: 10),
      ],
      SoftButton(_picked == null && p.photo == null ? 'Add photo' : 'Change photo', icon: Icons.photo_camera_outlined, onPressed: () async {
        final names = await choosePhotos(context, c, single: true);
        if (names.isEmpty) return;
        // Keep the path, because the collection can still change.
        setState(() => _picked = app.photoFile(c, names.first).path);
      }),
    ]);
  }
}
