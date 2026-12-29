import 'package:flutter/material.dart';

import '../app_state.dart';
import '../core/logic.dart';
import '../core/models.dart';
import 'common.dart';
import 'visit.dart';

Future<void> startExploring(BuildContext context) async {
  final app = AppScope.read(context);
  final past = await openSheet<bool>(context, (context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SheetTitle('Explore', action: 'Cancel'),
        const SizedBox(height: 6),
        Rows([
          ListTile(leading: const Icon(Icons.explore_outlined), title: const Text('Start now'), subtitle: const Text('Log each spot with one or two taps as you walk'), onTap: () => Navigator.pop(context, false)),
          ListTile(leading: const Icon(Icons.history), title: const Text('Add a past exploration'), subtitle: const Text('From last week, or from years ago'), onTap: () => Navigator.pop(context, true)),
        ]),
      ]));
  if (past == null || !context.mounted) return;
  past ? await openPage<void>(context, const PastExploration()) : app.startExploring();
}

/// Bottom card of the map while exploring.
class ExploringCard extends StatelessWidget {
  const ExploringCard({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), n = app.explored.length, next = app.nextToLog;
    return Material(
        color: Colors.white, elevation: 4, borderRadius: BorderRadius.circular(20),
        child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Exploring', style: TextStyle(fontWeight: FontWeight.w700)), Note('${count(n, 'visit')} logged')])),
                TextButton(
                    onPressed: () {
                      if (n > 0) {
                        openPage<void>(context, const FinishExploration());
                      } else {
                        app.finishExploring();
                        toast(context, 'Exploration ended, nothing logged');
                      }
                    },
                    child: const Text('Finish')),
              ]),
              if (next == null) const Note('Use + to add a spot.') else ...[
                const SizedBox(height: 6),
                Text(next.place.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                Note('Closest, ${awayText(app, next.place)}'),
                const SizedBox(height: 8),
                Padding(padding: const EdgeInsets.only(right: 8), child: FilledButton(onPressed: () => logVisit(context, next.collection, next.place), child: const Text('Log visit'))),
              ],
            ])));
  }
}

class FinishExploration extends StatefulWidget {
  const FinishExploration({super.key});
  @override
  State<FinishExploration> createState() => _FinishExplorationState();
}

class _FinishExplorationState extends State<FinishExploration> {
  Conditions? _shared;
  bool _changed = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), all = app.explored, weather = all.any((r) => app.wantsWeather(r.collection));
    final shared = _changed ? _shared! : (all.where((r) => app.wantsWeather(r.collection)).firstOrNull?.visit.conditions ?? Conditions()).copy();
    return FormPage(
        title: 'Finish exploring',
        onSave: () {
          app.finishExploring(shared: _changed ? _shared : null);
          Navigator.pop(context);
          toast(context, '${count(all.length, 'visit')} saved');
        },
        children: [
          const Note('Your visits are already saved. Check the conditions, or leave them as they are.'),
          if (weather) ...[
            ConditionsEditor(collection: null, value: shared, onChanged: () => setState(() { _shared = shared; _changed = true; })),
            const SizedBox(height: 8),
            const Note('A change here applies to every visit except those you changed one by one.'),
          ],
          const Heading('Visits'),
          for (final r in all)
            Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Rows([ListTile(leading: CollectionTile(r.collection, size: 32), title: Text(r.place.name), subtitle: Text('${TimeOfDay.fromDateTime(r.visit.date).format(context)} · ${visitText(r.collection, r.visit)}'), trailing: const Icon(Icons.chevron_right), onTap: () => openPage<void>(context, VisitForm(r.collection, r.place, r.visit)))])),
        ]);
  }
}

class PastExploration extends StatefulWidget {
  const PastExploration({super.key});
  @override
  State<PastExploration> createState() => _PastExplorationState();
}

class _PastExplorationState extends State<PastExploration> {
  late DateTime _date = AppScope.read(context).now();
  DatePrecision _precision = DatePrecision.day;
  bool _hasTime = false, _loading = false, _askedOnce = false;
  Conditions _conditions = Conditions(source: ConditionSource.waiting);
  int _ask = 0;
  final Map<String, (PlaceRef, Visit)> _visits = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_askedOnce) {
      _askedOnce = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _fill());
    }
  }

  /// The day's weather around the chosen places, or around the user.
  Future<void> _fill() async {
    if (_conditions.source == ConditionSource.user || !mounted) return;
    final app = AppScope.read(context), c = app.active.where(app.wantsWeather).firstOrNull;
    final p = _visits.values.where((v) => app.wantsWeather(v.$1.collection)).firstOrNull?.$1.place;
    final at = p != null ? (p.latitude, p.longitude) : app.herePoint, ask = ++_ask;
    if (c == null || at == null) return;
    setState(() => _loading = true);
    final x = await app.conditionsFor(c, at.$1, at.$2, _date, _precision, hasTime: _hasTime);
    if (!mounted || ask != _ask) return;
    setState(() {
      _loading = false;
      if (_conditions.source != ConditionSource.user) _conditions = x;
    });
  }

  void _save() {
    final app = AppScope.read(context), id = newId();
    for (final (r, v) in _visits.values) {
      v
        ..date = _date
        ..precision = _precision
        ..hasTime = _hasTime
        ..explorationId = id
        // Unchanged weather is looked up for each place on its own.
        ..conditions = _conditions.source == ConditionSource.user
            ? app.onlyRecorded(r.collection, _conditions)
            : Conditions(source: app.wantsWeather(r.collection) && _precision == DatePrecision.day ? ConditionSource.waiting : ConditionSource.none);
      app.saveVisit(r.collection, r.place, v, quick: true);
    }
    Navigator.pop(context);
    toast(context, '${count(_visits.length, 'visit')} saved');
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), weather = app.active.any(app.wantsWeather);
    return FormPage(title: 'Past exploration', onSave: _visits.isEmpty ? null : _save, children: [
      const Note('Add everything from one outing together.'),
      WhenEditor(date: _date, precision: _precision, hasTime: _hasTime, onChanged: (d, p, t) {
        _date = d;
        _precision = p;
        _hasTime = t;
        _conditions.source == ConditionSource.user ? setState(() {}) : _fill();
      }),
      const Heading('Where did you go?'),
      for (final e in _visits.entries)
        Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Rows([
              ListTile(leading: CollectionTile(e.value.$1.collection, size: 32), title: Text(e.value.$1.place.name), subtitle: Text(e.value.$1.collection.name), trailing: IconButton(tooltip: 'Remove ${e.value.$1.place.name}', icon: const Icon(Icons.close), onPressed: () => setState(() => _visits.remove(e.key)))),
              if (e.value.$1.collection.countable(e.value.$1.place.tags).isNotEmpty) Amounts(e.value.$1.collection, e.value.$1.collection.countable(e.value.$1.place.tags), e.value.$2.amounts, () => setState(() {})),
              Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: PhotoStrip(e.value.$1.collection, e.value.$2.photos, onChanged: () => setState(() {}))),
            ])),
      SoftButton(_visits.isEmpty ? 'Choose places' : 'Change places', onPressed: () async {
        await openSheet<void>(context, (context) => StatefulBuilder(builder: (context, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SheetTitle('Where did you go?'),
              for (final c in app.active) ...[
                OwnerLine(c), const SizedBox(height: 8),
                Rows([
                  for (final p in [...c.places]..sort((a, b) => a.name.compareTo(b.name)))
                    CheckboxListTile.adaptive(title: Text(p.name), value: _visits.containsKey(p.id), onChanged: (on) => set(() => on! ? _visits[p.id] = ((collection: c, place: p), Visit(id: newId(), date: _date)) : _visits.remove(p.id))),
                  if (c.places.isEmpty) const ListTile(title: Text('No places yet')),
                ]),
                const SizedBox(height: 14),
              ],
            ])));
        _conditions.source == ConditionSource.user ? setState(() {}) : await _fill();
        if (mounted) setState(() {});
      }),
      if (weather) ConditionsEditor(collection: null, value: _conditions, loading: _loading, exactDay: _precision == DatePrecision.day, onChanged: () => setState(() {})),
    ]);
  }
}
