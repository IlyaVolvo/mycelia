import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/logic.dart';
import '../core/models.dart';
import '../core/templates.dart';
import '../data/transfer.dart';
import '../services/native.dart';
import 'alerts.dart';
import 'common.dart';
import 'place.dart';
import 'tags.dart';
import 'visit.dart';

class LibraryTab extends StatelessWidget {
  const LibraryTab({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), off = app.collections.where((c) => !c.active).toList();
    Widget row(Collection c) => ListTile(leading: CollectionTile(c), title: Text(c.name), subtitle: Text('${count(c.places.length, 'place')} · ${count(c.tags.length, 'tag')} · ${count(c.rules.length, 'rule')}'), trailing: const Icon(Icons.chevron_right), onTap: () => openPage<void>(context, CollectionPage(c.id)));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
      Row(children: [const Expanded(child: BigTitle('Library', size: 32)), IconButton(tooltip: 'Settings', onPressed: () => openPage<void>(context, const SettingsPage()), icon: const Icon(Icons.settings_outlined))]),
      const Note('Each collection has its own places, tags and alerts.'),
      if (app.unreadable.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Banner2('Could not open ${app.unreadable.join(', ')}.', 'Its file is still on this phone and was not changed.')),
      const Heading('Active'),
      if (app.active.isEmpty) const Note('None. The map is empty and no alerts run.') else Rows([...app.active.map(row)]),
      if (off.isNotEmpty) ...[const Heading('Not active'), Rows([...off.map(row)]), const SizedBox(height: 8), const Note('Kept on this phone, but hidden from the map and silent.')],
      const SizedBox(height: 18),
      SoftButton('Add collection', icon: Icons.add, onPressed: () => openPage<void>(context, const CollectionForm())),
    ]);
  }
}

class CollectionPage extends StatefulWidget {
  const CollectionPage(this.id, {super.key});
  final String id;
  @override
  State<CollectionPage> createState() => _CollectionPageState();
}

class _CollectionPageState extends State<CollectionPage> {
  bool _byName = false;
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), c = app.collection(widget.id);
    if (c == null) return const Scaffold();
    final places = [...c.places]..sort((a, b) => _byName || app.here == null ? a.name.toLowerCase().compareTo(b.name.toLowerCase()) : app.distanceTo(a)!.compareTo(app.distanceTo(b)!));
    final todo = c.places.fold(0, (n, p) => n + p.visits.where((v) => v.needsDetails).length);
    Widget link(IconData i, String t, VoidCallback go, [String n = '']) => ListTile(leading: Icon(i, color: Color(c.color)), title: Text(t), trailing: Row(mainAxisSize: MainAxisSize.min, children: [Text(n), const Icon(Icons.chevron_right)]), onTap: go);
    return DetailPage(collection: c, action: 'Edit', onAction: () => openPage<void>(context, CollectionForm(collection: c)), children: [
      Row(children: [CollectionTile(c, size: 44), const SizedBox(width: 12), Expanded(child: BigTitle(c.name))]),
      const SizedBox(height: 16),
      Rows([SwitchListTile.adaptive(title: const Text('Active'), subtitle: Text(c.active ? 'On the map, and its alerts run' : 'Hidden from the map, and no alerts'), value: c.active, onChanged: (on) => app.setActive(c, on))]),
      const SizedBox(height: 12),
      Rows([
        link(Icons.sell_outlined, 'Tags', () => openPage<void>(context, TagsPage(c)), '${c.tags.length}'),
        if (todo > 0) link(Icons.checklist, 'Visits to complete', () => openPage<void>(context, ToCompletePage(c)), '$todo'),
        link(Icons.file_open_outlined, 'Import places', () => _import(c)),
        if (c.places.isNotEmpty) link(Icons.ios_share, 'Export this collection', () => _export(c)),
      ]),
      Heading(count(places.length, 'place')),
      if (places.isEmpty) const Note('Add one from the map, or import a file.') else ...[
        Segments<bool>(options: const {false: 'Nearest', true: 'Name'}, value: _byName, onChanged: (v) => setState(() => _byName = v)),
        const SizedBox(height: 12),
        Rows([for (final p in places) PlaceTile(c, p)]),
      ],
    ]);
  }

  Future<void> _import(Collection c) async {
    try {
      final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'Places', extensions: ['geojson', 'json', 'csv'], uniformTypeIdentifiers: ['public.json', 'public.comma-separated-values-text', 'public.geojson', 'public.data'])]);
      if (f == null) return;
      final preview = readImport(c, f.name, await f.readAsString());
      if (mounted) await openPage<void>(context, ImportPage(c, f.name, preview));
    } on FormatException catch (e) {
      if (mounted) await _problem('This file could not be read', e.message);
    } catch (_) {
      if (mounted) await _problem('This file could not be read', 'Use a GeoJSON or CSV file saved as UTF-8 text.');
    }
  }

  Future<void> _problem(String title, String text) => showDialog<void>(context: context, builder: (context) => AlertDialog(title: Text(title), content: Text(text), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))]));

  Future<void> _export(Collection c) async {
    final csv = await openSheet<bool>(context, (context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SheetTitle('Export', action: 'Cancel'),
          const Note('The file holds exact locations. Photos are not included.'),
          const SizedBox(height: 12),
          Rows([
            ListTile(title: const Text('GeoJSON'), subtitle: const Text('Best for importing again, or for map software'), onTap: () => Navigator.pop(context, false)),
            ListTile(title: const Text('CSV'), subtitle: const Text('For a spreadsheet, one row per visit'), onTap: () => Navigator.pop(context, true)),
          ]),
        ]));
    if (csv == null) return;
    final folder = await (await getTemporaryDirectory()).createTemp('export');
    try {
      final name = c.name.replaceAll(RegExp(r'[^\p{L}\p{N} _-]', unicode: true), '').trim();
      final f = File(path.join(folder.path, '${name.isEmpty ? 'places' : name}.${csv ? 'csv' : 'geojson'}'));
      await f.writeAsString(csv ? '\uFEFF${toCsv(c)}' : toGeoJson(c));
      if (!mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], sharePositionOrigin: box == null ? null : Rect.fromLTWH(0, 0, box.size.width, 1)));
    } finally {
      await folder.delete(recursive: true);
    }
  }
}

/// Nothing is saved until the user confirms.
class ImportPage extends StatefulWidget {
  const ImportPage(this.collection, this.fileName, this.preview, {super.key});
  final Collection collection;
  final String fileName;
  final ImportPreview preview;
  @override
  State<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends State<ImportPage> {
  bool _keep = false;
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), p = widget.preview, twice = p.places.where((x) => x.duplicateOf != null).length;
    final fresh = p.places.length - twice, n = _keep ? p.places.length : fresh;
    return FormPage(title: 'Import places', collection: widget.collection, save: 'Import', onSave: n == 0 ? null : () {
      app.import(widget.collection, p, keepDuplicates: _keep);
      Navigator.pop(context);
      toast(context, '${count(n, 'place')} imported');
    }, children: [
      OwnerLine(widget.collection),
      const SizedBox(height: 8),
      Note(widget.fileName),
      const SizedBox(height: 12),
      Rows([
        ListTile(leading: const Icon(Icons.check_circle, color: good), title: Text('${count(fresh, 'new place')} ready')),
        if (twice > 0) ListTile(leading: const Icon(Icons.copy_all_outlined), title: Text('$twice already here'), subtitle: const Text('Same name, within 50 m')),
        if (p.problems.isNotEmpty) ListTile(leading: const Icon(Icons.error_outline, color: danger), title: Text(count(p.problems.length, 'problem')), subtitle: Text('${p.problems.take(8).join('\n')}${p.problems.length > 8 ? '\nand ${p.problems.length - 8} more' : ''}')),
      ]),
      if (twice > 0) ...[const Heading('Places already here'), Segments<bool>(options: const {false: 'Skip them', true: 'Add anyway'}, value: _keep, onChanged: (v) => setState(() => _keep = v))],
      if (p.places.isNotEmpty) ...[
        const Heading('Places'),
        Rows([for (final x in p.places.take(50)) ListTile(title: Text(x.name), subtitle: Text([x.tags.map((t) => t.last).join(', '), if (x.visits.isNotEmpty) count(x.visits.length, 'visit')].where((s) => s.isNotEmpty).join(' · ')), trailing: x.duplicateOf == null ? null : const Text('Here'))]),
        if (p.places.length > 50) Padding(padding: const EdgeInsets.only(top: 8), child: Note('and ${p.places.length - 50} more')),
      ],
      const SizedBox(height: 12),
      const Note('Tags that are missing in this collection are added.'),
    ]);
  }
}

class CollectionForm extends StatefulWidget {
  const CollectionForm({super.key, this.collection, this.first = false});
  final Collection? collection;
  final bool first;
  @override
  State<CollectionForm> createState() => _CollectionFormState();
}

class _CollectionFormState extends State<CollectionForm> {
  late Collection? old = widget.collection;
  Template _template = templates.first;
  late String _name = old?.name ?? '', _icon = old?.icon ?? _template.icon;
  late int _color = old?.color ?? _template.color;
  late final Set<RecordedField> _fields = {...(old?.fields ?? _template.fields)};
  late final List<Category> _categories = [for (final c in old?.categories ?? <Category>[]) Category(id: c.id, name: c.name)];
  final Set<String> _without = {};

  void _use(Template t) => setState(() {
        _template = t;
        _icon = t.icon;
        _color = t.color;
        _without.clear();
        _fields
          ..clear()
          ..addAll(t.fields);
      });

  void _save() {
    final app = AppScope.read(context), c = old;
    if (c == null) {
      final made = fromTemplate(_template, name: _name.trim().isEmpty ? _template.name : _name.trim(), starter: {..._template.categories.keys}..removeAll(_without))
        ..icon = _icon
        ..color = _color
        ..fields.clear()
        ..fields.addAll(_fields);
      app.addCollection(made);
      if (widget.first) return;
      Navigator.pop(context);
      toast(context, 'Collection added. Turn on Active to use it on the map.');
      return;
    }
    c
      ..name = _name.trim()
      ..icon = _icon
      ..color = _color
      ..fields.clear()
      ..fields.addAll(_fields)
      ..categories.clear()
      ..categories.addAll(_categories.where((x) => x.name.trim().isNotEmpty || c.tags.any((t) => t.categoryId == x.id)));
    app.saveSetup(c);
    Navigator.pop(context);
    toast(context, 'Collection saved');
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), c = old, taken = app.collections.any((x) => x != c && x.name.toLowerCase() == (_name.trim().isEmpty ? _template.name : _name.trim()).toLowerCase());
    final ok = (c == null || _name.trim().isNotEmpty) && !taken && (c == null || _categories.any((x) => x.name.trim().isNotEmpty) && _categories.every((x) => x.name.trim().isNotEmpty || c.tags.every((t) => t.categoryId != x.id)));
    final body = [
      if (c == null) ...[
        const Heading('Start from'),
        Rows([
          for (final t in templates)
            ListTile(
                leading: Container(width: 36, height: 36, decoration: BoxDecoration(color: Color(t.color), borderRadius: BorderRadius.circular(10)), child: Icon(collectionIcon(t.icon), color: Colors.white, size: 21)),
                title: Text(t.name), subtitle: Text(t.tags.isEmpty ? 'No tags; make your own' : '${t.categories.values.join(', ')} · ${t.tags.length} tags'),
                trailing: Icon(t == _template ? Icons.check_circle : Icons.circle_outlined, color: t == _template ? Color(_color) : const Color(0xFFB9C7C1)), onTap: () => _use(t))
        ]),
      ],
      Field(label: 'Name', hint: c == null ? _template.name : 'Collection name', value: _name, onChanged: (s) => setState(() => _name = s)),
      if (taken) const Padding(padding: EdgeInsets.only(top: 6), child: Note('You already have a collection with this name.')),
      const Heading('Icon and color'),
      Picks([for (final i in collectionIcons) ChoiceChip(label: Icon(collectionIcon(i), size: 22, color: _icon == i ? Colors.white : ink, semanticLabel: i), selected: _icon == i, showCheckmark: false, selectedColor: Color(_color), backgroundColor: Colors.white, onSelected: (_) => setState(() => _icon = i))]),
      const SizedBox(height: 8),
      Row(children: [
        for (final (i, x) in collectionColors.indexed)
          Padding(padding: const EdgeInsets.only(right: 12), child: Semantics(button: true, selected: _color == x, label: 'Color ${i + 1}', child: GestureDetector(onTap: () => setState(() => _color = x), child: CircleAvatar(radius: 21, backgroundColor: Color(x), child: _color == x ? const Icon(Icons.check, color: Colors.white) : null))))
      ]),
      if (c == null && _template.tags.isNotEmpty) ...[
        const Heading('Starter tags'),
        Rows([
          for (final e in _template.categories.entries)
            SwitchListTile.adaptive(title: Text(e.value), subtitle: Text(_template.tags.where((t) => t.$3 == e.key).map((t) => t.$2).join(', ')), value: !_without.contains(e.key), onChanged: (on) => setState(() => on ? _without.remove(e.key) : _without.add(e.key)))
        ]),
        const SizedBox(height: 8),
        const Note('You can change every tag later.'),
      ],
      if (c != null) ...[
        const Heading('Categories'),
        const Note('Tags are grouped by these. Amounts are recorded for tags in the first one.'),
        for (final x in _categories)
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                Expanded(child: Field(key: ValueKey(x.id), value: x.name, hint: 'Category name', onChanged: (s) => setState(() => x.name = s))),
                IconButton(tooltip: c.tags.any((t) => t.categoryId == x.id) ? 'This category still has tags' : 'Remove category', onPressed: _categories.length < 2 || c.tags.any((t) => t.categoryId == x.id) ? null : () => setState(() => _categories.remove(x)), icon: const Icon(Icons.close)),
              ])),
        const SizedBox(height: 10),
        SoftButton('Add category', icon: Icons.add, onPressed: () => setState(() => _categories.add(Category(id: newId(), name: '')))),
      ],
      const Heading('What to record'),
      Rows([for (final f in RecordedField.values) SwitchListTile.adaptive(title: Text(f.label), value: _fields.contains(f), onChanged: (on) => setState(() => on ? _fields.add(f) : _fields.remove(f)))]),
      const SizedBox(height: 8),
      const Note('Dates are always recorded. Turning something off keeps what you already have.'),
      if (c != null && app.collections.length > 1) ...[
        const SizedBox(height: 26),
        SoftButton('Delete collection', color: danger, onPressed: () async {
          final sure = await confirm(context, 'Delete ${c.name}?', 'This removes its ${count(c.places.length, 'place')}, ${count(c.tags.length, 'tag')}, ${count(c.rules.length, 'alert rule')}, goals and photos from this phone. Other collections are not affected. To keep a copy of the places, cancel and export first.', 'Delete');
          if (!sure || !context.mounted) return;
          Navigator.popUntil(context, (r) => r.isFirst);
          app.deleteCollection(c);
        }),
      ],
    ];
    if (widget.first) {
      return Scaffold(
          body: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(16, 24, 16, 24), children: [const BigTitle('Your first collection'), const SizedBox(height: 8), const Note('A collection holds places of one kind. You can add more later, each fully separate.'), ...body])),
          bottomNavigationBar: SafeArea(minimum: const EdgeInsets.all(16), child: FilledButton(onPressed: ok ? _save : null, child: const Text('Create collection'))));
    }
    return FormPage(title: c == null ? 'New collection' : 'Edit collection', onSave: ok ? _save : null, save: c == null ? 'Add' : 'Save', children: body);
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final (name, text) = switch (app.access) {
      LocationAccess.always => ('Always', 'Alerts work with the app closed.'),
      LocationAccess.whileUsing => ('While using the app', 'Alerts work only while the app is open.'),
      LocationAccess.off => ('Off', 'No distances and no alerts.'),
      LocationAccess.notAsked => ('Not asked yet', 'No distances and no alerts.'),
    };
    return DetailPage(title: 'Settings', children: [
      const Heading('Permissions'),
      Rows([
        ListTile(title: Text('Location: $name'), subtitle: Text(text), trailing: const Icon(Icons.chevron_right), onTap: app.access == LocationAccess.notAsked ? () => askLocation(context) : app.native.openSettings),
        ListTile(title: Text('Notifications: ${app.notifications ? 'On' : 'Off'}'), trailing: const Icon(Icons.chevron_right), onTap: app.notifications ? app.native.openSettings : () => askNotifications(context)),
      ]),
      const SizedBox(height: 8),
      const Note('iPhone gives permission to the app as a whole, so it applies to every active collection.'),
      const Heading('Alerts'),
      const Note('Each place alerts at most once every 12 hours. A new place starts with that pause, because you are standing there.'),
      const Heading('Your data'),
      const Note('Places, visits and photos are stored on this phone, and in its backups if you use them. There is no account.\n\nTwo things use the internet. Weather, from Open-Meteo.com, gets dates and an area about 10 km wide, never a place itself. The map, from OpenStreetMap, gets the area you are looking at.'),
      const SizedBox(height: 20),
      SoftButton('Licenses', onPressed: () => showLicensePage(context: context, applicationName: 'Mycelia')),
    ]);
  }
}
