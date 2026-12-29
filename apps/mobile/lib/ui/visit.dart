import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/logic.dart';
import '../core/models.dart';
import 'common.dart';
import 'tags.dart';

/// Weather, temperature, rain and the other measured fields. Any change by the
/// user marks the values as theirs, so they are not replaced later.
class ConditionsEditor extends StatelessWidget {
  const ConditionsEditor({super.key, required this.collection, required this.value, required this.onChanged, this.exactDay = true, this.loading = false});

  /// Null shows every field.
  final Collection? collection;
  final Conditions value;
  final VoidCallback onChanged;
  final bool exactDay, loading;

  void _set(void Function() change) {
    change();
    value.source = ConditionSource.user;
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final weather = collection?.records(RecordedField.weather) ?? true, temperature = collection?.records(RecordedField.temperature) ?? true;
    if (!weather && !temperature) return const SizedBox();
    Widget number(NumField f) => Field(
        label: '${f.name}, ${f.unit}', number: true, hint: '–', value: value.value(f.key) == null ? '' : num1(value.value(f.key)!),
        onChanged: (s) => _set(() => value.setValue(f.key, parseNumber(s))));
    final note = loading
        ? 'Looking up this day…'
        : switch (value.source) {
            ConditionSource.service => 'Filled in for this day and area. Change anything that was different on the spot.',
            ConditionSource.user => 'Entered by you.',
            ConditionSource.waiting => 'No signal. This fills in by itself later.',
            ConditionSource.none => exactDay ? 'Nothing recorded for this day. Enter what you remember.' : 'Enter what you remember. With an exact day this fills in by itself.',
          };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Heading('Conditions'),
      Note(note),
      if (weather) ...[
        const Heading('Weather'),
        Picks([for (final w in weatherKinds) Pick(w, selected: value.weather == w, onTap: () => _set(() => value.weather = value.weather == w ? null : w))]),
      ],
      if (temperature) number(temperatureField),
      if (weather) ...[
        Heading('Rain in the 3 days before${value.rainMm == null ? '' : ' · ${num1(value.rainMm!)} mm'}'),
        Picks([for (final (i, n) in rainNames.indexed) Pick(n, selected: value.rain == i, onTap: () => _set(() => value.rain = value.rain == i ? null : i))]),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [for (final (i, f) in extraFields.indexed) ...[if (i > 0) const SizedBox(width: 10), Expanded(child: number(f))]]),
      ],
    ]);
  }
}

/// Thumbnails with an "Add photo" button.
class PhotoStrip extends StatelessWidget {
  const PhotoStrip(this.collection, this.photos, {super.key, required this.onChanged});
  final Collection collection;
  final List<String> photos;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Heading('Photos (optional)'),
      SizedBox(
          height: 56 + MediaQuery.textScalerOf(context).scale(36),
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final (i, f) in photos.indexed)
              Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Semantics(
                      button: true, label: 'Open photo ${i + 1}',
                      child: GestureDetector(
                          onTap: () => openSheet<void>(context, (context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                const SheetTitle('Photo'),
                                ClipRRect(borderRadius: BorderRadius.circular(16), child: SizedBox(height: 380, child: PhotoView(app.photoFile(collection, f), fit: BoxFit.contain))),
                                const SizedBox(height: 14),
                                SoftButton('Remove photo', color: danger, onPressed: () {
                                  photos.removeAt(i);
                                  Navigator.pop(context);
                                  onChanged();
                                }),
                              ])),
                          child: ClipRRect(borderRadius: BorderRadius.circular(14), child: SizedBox(width: 92, height: 92, child: PhotoView(app.photoFile(collection, f), width: 92)))))),
            Semantics(
                button: true,
                child: GestureDetector(
                    onTap: () async {
                      final names = await choosePhotos(context, collection);
                      if (names.isEmpty) return;
                      photos.addAll(names);
                      onChanged();
                    },
                    child: Container(
                        width: 92, decoration: BoxDecoration(color: const Color(0xFFDFEAEA), borderRadius: BorderRadius.circular(14)),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Icon(Icons.photo_camera_outlined, color: Theme.of(context).colorScheme.primary),
                          const SizedBox(height: 4),
                          Text('Add photo', style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.primary)),
                        ])))),
          ])),
    ]);
  }
}

/// Camera or library. Reduced copies are kept in the collection's folder.
Future<List<String>> choosePhotos(BuildContext context, Collection c, {bool single = false}) async {
  final app = AppScope.read(context);
  final camera = await openSheet<bool>(context, (context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SheetTitle('Add a photo', action: 'Cancel'),
        const Note('A reminder for you. It stays on this phone and is not used for anything else.'),
        const SizedBox(height: 12),
        Rows([
          ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Take a photo'), onTap: () => Navigator.pop(context, true)),
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Choose from your photos'), onTap: () => Navigator.pop(context, false)),
        ]),
      ]));
  if (camera == null) return [];
  try {
    final p = ImagePicker();
    final files = camera || single
        ? [?await p.pickImage(source: camera ? ImageSource.camera : ImageSource.gallery, maxWidth: 2000, maxHeight: 2000, imageQuality: 85, requestFullMetadata: false)]
        : await p.pickMultiImage(maxWidth: 2000, maxHeight: 2000, imageQuality: 85, requestFullMetadata: false);
    return [for (final f in files) await app.addPhoto(c, f.path)];
  } catch (_) {
    if (context.mounted) toast(context, camera ? 'The camera could not be opened. Check access in Settings.' : 'The photos could not be added.');
    return [];
  }
}

/// Two taps on the spot: how much, then save.
Future<void> logVisit(BuildContext context, Collection c, Place p) async {
  final app = AppScope.read(context), v = app.newVisit(c);
  final more = await openSheet<bool>(
      context,
      (context) => StatefulBuilder(builder: (context, set) {
            final tags = c.countable(p.tags).toList(), wx = app.wantsWeather(c);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SheetTitle(p.name, action: 'Cancel'),
              Note('Now. Date${wx ? ', place and weather are' : ' and place are'} filled in for you.'),
              if (tags.isNotEmpty) ...[const Heading('How much did you find?'), Amounts(c, tags, v.amounts, () => set(() {}))],
              PhotoStrip(c, v.photos, onChanged: () => set(() {})),
              const SizedBox(height: 18),
              FilledButton(onPressed: () => Navigator.pop(context, false), child: const Text('Save visit')),
              const SizedBox(height: 8),
              SoftButton('Add more now', onPressed: () => Navigator.pop(context, true)),
            ]);
          }),
      collection: c);
  if (more == null || !context.mounted) return;
  if (more) {
    await openPage<void>(context, VisitForm(c, p, v, isNew: true));
  } else {
    app.saveVisit(c, p, v, quick: true);
    toast(context, 'Visit saved');
  }
}

/// Exact day, month or year.
class WhenEditor extends StatelessWidget {
  const WhenEditor({super.key, required this.date, required this.precision, required this.hasTime, required this.onChanged});
  final DateTime date;
  final DatePrecision precision;
  final bool hasTime;
  final void Function(DateTime date, DatePrecision precision, bool hasTime) onChanged;

  @override
  Widget build(BuildContext context) {
    final now = AppScope.of(context).now();
    // Keep the day valid, and never in the future.
    DateTime at(int y, int m) {
      final d = DateTime(y, m, precision == DatePrecision.day ? date.day.clamp(1, DateTime(y, m + 1, 0).day) : 1);
      return d.isAfter(now) ? DateTime(now.year, now.month) : d;
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Heading('When'),
      Segments<DatePrecision>(options: const {DatePrecision.day: 'Exact day', DatePrecision.month: 'Month', DatePrecision.year: 'Year only'}, value: precision, onChanged: (p) => onChanged(date, p, p == DatePrecision.day && hasTime)),
      const SizedBox(height: 10),
      if (precision == DatePrecision.day)
        Row(children: [
          Expanded(child: SoftButton(dayText(date), icon: Icons.calendar_today, onPressed: () async {
            final d = await showDatePicker(context: context, initialDate: date, firstDate: DateTime(1950), lastDate: now);
            if (d != null) onChanged(DateTime(d.year, d.month, d.day, date.hour, date.minute), precision, hasTime);
          })),
          const SizedBox(width: 10),
          Expanded(child: SoftButton(hasTime ? TimeOfDay.fromDateTime(date).format(context) : 'Add time', icon: Icons.schedule, onPressed: () async {
            final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(date));
            if (t != null) onChanged(DateTime(date.year, date.month, date.day, t.hour, t.minute), precision, true);
          })),
        ])
      else
        Row(children: [
          if (precision == DatePrecision.month) ...[
            Expanded(child: DropdownButtonFormField<int>(initialValue: date.month, items: [for (var m = 1; m <= 12; m++) DropdownMenuItem(value: m, child: Text(monthNames[m - 1]))], onChanged: (m) => onChanged(at(date.year, m!), precision, false))),
            const SizedBox(width: 10),
          ],
          Expanded(child: DropdownButtonFormField<int>(initialValue: date.year, items: [for (var y = now.year; y >= 1950; y--) DropdownMenuItem(value: y, child: Text('$y'))], onChanged: (y) => onChanged(at(y!, date.month), precision, false))),
        ]),
    ]);
  }
}

class VisitForm extends StatefulWidget {
  const VisitForm(this.collection, this.place, this.visit, {super.key, this.isNew = false});
  final Collection collection;
  final Place place;
  final Visit visit;
  final bool isNew;
  @override
  State<VisitForm> createState() => _VisitFormState();
}

class _VisitFormState extends State<VisitForm> {
  Collection get c => widget.collection;
  late final Visit v = widget.visit.copy();
  bool _loading = false;
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (v.conditions.source == ConditionSource.waiting) _fill();
    });
  }

  Future<void> _fill() async {
    final ask = ++_asked;
    setState(() => _loading = true);
    final x = await AppScope.read(context).conditionsFor(c, widget.place.latitude, widget.place.longitude, v.date, v.precision, hasTime: v.hasTime);
    // Ignore an answer for a date that was changed meanwhile, or after typing.
    if (!mounted || ask != _asked) return;
    setState(() {
      _loading = false;
      if (v.conditions.source != ConditionSource.user) v.conditions = x;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), tags = {...c.countable(widget.place.tags), ...v.amounts.keys};
    return FormPage(
        title: widget.isNew ? 'Add a visit' : 'Edit visit', collection: c,
        onSave: () {
          app.saveVisit(c, widget.place, v);
          Navigator.pop(context);
          toast(context, 'Visit saved');
        },
        children: [
          BigTitle(widget.place.name, size: 24),
          OwnerLine(c),
          WhenEditor(date: v.date, precision: v.precision, hasTime: v.hasTime, onChanged: (d, p, t) {
            v
              ..date = d
              ..precision = p
              ..hasTime = t;
            v.conditions.source == ConditionSource.user ? setState(() {}) : _fill();
          }),
          if (c.records(RecordedField.amounts)) ...[
            const Heading('How much did you find?'),
            if (tags.isNotEmpty) ...[Amounts(c, tags, v.amounts, () => setState(() {})), const SizedBox(height: 10)],
            SoftButton('Found something else', onPressed: () async {
              final chosen = {...v.amounts.keys};
              await pickTags(context, c, chosen, title: 'What else did you find?');
              setState(() {
                v.amounts.removeWhere((k, _) => !chosen.contains(k));
                for (final i in c.countable(chosen)) {
                  v.amounts.putIfAbsent(i, () => 1);
                }
              });
            }),
          ],
          PhotoStrip(c, v.photos, onChanged: () => setState(() {})),
          ConditionsEditor(collection: c, value: v.conditions, exactDay: v.precision == DatePrecision.day, loading: _loading, onChanged: () => setState(() {})),
          Field(label: 'Description (optional)', hint: 'What you saw this time', lines: 3, value: v.notes, onChanged: (s) => v.notes = s),
          if (!widget.isNew) ...[
            const SizedBox(height: 24),
            SoftButton('Delete visit', color: danger, onPressed: () async {
              if (!await confirm(context, 'Delete this visit?', v.photos.isEmpty ? 'What you recorded for ${dateText(widget.visit)} is removed.' : 'What you recorded for ${dateText(widget.visit)} is removed, with its photos in this app.', 'Delete')) return;
              app.deleteVisit(c, widget.place, widget.visit);
              if (context.mounted) Navigator.pop(context);
            }),
          ],
        ]);
  }
}

/// Visits logged quickly, with something still missing.
class ToCompletePage extends StatelessWidget {
  const ToCompletePage(this.collection, {super.key});
  final Collection collection;
  @override
  Widget build(BuildContext context) {
    AppScope.of(context);
    final rows = [for (final p in collection.places) for (final v in p.visits) if (v.needsDetails) (p, v)]..sort((a, b) => b.$2.date.compareTo(a.$2.date));
    return DetailPage(title: 'Visits to complete', collection: collection, children: [
      const Note('Logged quickly, with something still missing. Fill them in when you like, or leave them.'),
      const SizedBox(height: 14),
      if (rows.isEmpty) const Text('All done', style: TextStyle(fontWeight: FontWeight.w600)) else Rows([
        for (final (p, v) in rows)
          ListTile(title: Text(p.name), subtitle: Text('${dateText(v)} · ${visitText(collection, v)}\nMissing: ${missingDetails(collection, p, v).join(', ')}'), trailing: const Icon(Icons.chevron_right), onTap: () => openPage<void>(context, VisitForm(collection, p, v)))
      ]),
    ]);
  }
}
