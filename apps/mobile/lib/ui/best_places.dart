import 'package:flutter/material.dart';

import '../app_state.dart';
import '../core/logic.dart';
import '../core/models.dart';
import 'alerts.dart';
import 'common.dart';
import 'map.dart';
import 'place.dart';
import 'suggest.dart';
import 'tags.dart';

export 'suggest.dart' show weekday;

(Collection, Goal)? currentGoal(AppState app, DayChoice choice) {
  final all = [for (final c in app.active) for (final g in c.goals) (c, g)];
  return all.where((x) => x.$1.id == choice.goal?.$1 && x.$2.id == choice.goal?.$2).firstOrNull ?? all.firstOrNull;
}

String _reasons(PlaceScore s) {
  final a = [...s.results]..sort((x, y) => y.importance - x.importance);
  String list(Iterable<CriterionResult> r) => r.map((x) => x.criterion.label.toLowerCase()).join(', ');
  final yes = a.where((r) => r.value != null && r.value! >= .7).take(3), no = a.where((r) => r.value != null && r.value! < .4).take(2);
  final t = [if (yes.isNotEmpty) 'For: ${list(yes)}', if (no.isNotEmpty) 'Against: ${list(no)}', if (s.missing.isNotEmpty) 'Not known: ${s.missing.map((m) => m.label.toLowerCase()).join(', ')}'].join('\n');
  return t.isEmpty ? 'Nothing stands out' : t;
}

class BestPlacesView extends StatelessWidget {
  const BestPlacesView(this.choice, this.day, {super.key, required this.showOnMap});
  final DayChoice choice;
  final DayConditions? day;
  final void Function(Collection c, Set<String> tags) showOnMap;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), current = currentGoal(app, choice);
    void create() => openPage<(String, String)>(context, GoalForm(collection: app.active.firstOrNull ?? app.collections.first)).then((g) => g == null ? null : choice.set(() => choice.goal = g));
    if (current == null) {
      return Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Card(
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Text('No goals yet', style: TextStyle(fontWeight: FontWeight.w600)),
                    const Note('A goal says what makes a place worth going to.'),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: app.active.isEmpty ? null : create, child: const Text('New goal')),
                  ]))));
    }
    final (c, g) = current;
    final ranked = rankPlaces(c, g, day: day, here: app.herePoint, now: app.now());
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 10),
      Picks([
        for (final x in app.active) for (final y in x.goals) Pick(y.name, icon: collectionIcon(x.icon), selected: identical(y, g), onTap: () => choice.set(() => choice.goal = (x.id, y.id))),
        Pick('New goal', icon: Icons.add, selected: false, onTap: create),
      ]),
      Heading('${count(ranked.length, 'place')}, best first', action: 'Edit goal', onAction: () => openPage<Object?>(context, GoalForm(collection: c, goal: g))),
      if (ranked.isEmpty) Note(g.tags.isEmpty ? 'No places in this collection yet.' : 'No places have these tags yet.') else ...[
        Rows([
          for (final s in ranked)
            ListTile(title: Text(s.place.name), subtitle: Text(_reasons(s)), trailing: LevelBadge(s.level, '${levelNames[s.level]} ${levelWord(c)}'), onTap: () => openPage<void>(context, WhyPage(c, g.id, s.place.id, choice)))
        ]),
        const SizedBox(height: 14),
        SoftButton('Show these on the map', onPressed: () => showOnMap(c, g.tags)),
      ],
      const SizedBox(height: 12),
      const Note('An estimate from your criteria, visits and the weather. Not a promise.'),
    ]);
  }
}

class WhyPage extends StatelessWidget {
  const WhyPage(this.collection, this.goalId, this.placeId, this.choice, {super.key});
  final Collection collection;
  final String goalId, placeId;
  final DayChoice choice;
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), c = collection, g = c.goals.where((g) => g.id == goalId).firstOrNull, p = c.place(placeId), day = choice.resolve(app);
    if (g == null || p == null) return const DetailPage(children: [Note('This is no longer there.')]);
    PlaceScore on(DayConditions? d) => scorePlace(c, g, p, day: d, here: app.herePoint, now: app.now());
    final s = on(day), best = choice.own != null ? <DayConditions>[] : app.forecast.where((d) => on(d).level == 2).toList();
    return DetailPage(collection: c, children: [
      Row(children: [Expanded(child: BigTitle(p.name)), LevelBadge(s.level, '${levelNames[s.level]} ${levelWord(c)}')]),
      OwnerLine(c),
      const SizedBox(height: 4),
      Note('${g.name} · ${choice.own != null ? 'conditions you entered' : day?.date == null ? 'no forecast' : '${weekday(day!.date!)}, ${monthNames[day.date!.month - 1]} ${day.date!.day}'}'),
      Heading('Why', action: 'Edit goal', onAction: () => openPage<Object?>(context, GoalForm(collection: c, goal: g))),
      Rows([for (final r in s.results) CheckRow(title: r.criterion.label, text: r.text, trailing: importanceNames[r.importance], value: r.value)]),
      if (s.missing.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Note('Not known yet: ${s.missing.map((m) => m.label.toLowerCase()).join(', ')}. Until then this place cannot rate high.')),
      if (choice.own == null && app.forecast.isNotEmpty) ...[
        const Heading('Best days, in the next 7'),
        Text(best.isEmpty ? 'None rate high.' : best.map((d) => '${weekday(d.date!)} ${d.date!.day}').join(', '), style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
      const SizedBox(height: 20),
      Row(children: [
        Expanded(child: FilledButton(onPressed: () => openDirections(context, p), child: const Text('Directions'))),
        const SizedBox(width: 10),
        Expanded(child: SoftButton('Open place', onPressed: () => openPage<void>(context, PlacePage(c, p.id)))),
      ]),
    ]);
  }
}

/// Returns the collection and goal ids when saved.
class GoalForm extends StatefulWidget {
  const GoalForm({super.key, required this.collection, this.goal});
  final Collection collection;
  final Goal? goal;
  @override
  State<GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends State<GoalForm> {
  late Collection c = widget.collection;
  late Goal g = widget.goal?.copy() ?? _fresh();
  Goal _fresh() => Goal(id: newId(), name: '', weights: {Criterion.conditions: 2, if (c.records(RecordedField.amounts)) Criterion.past: 2 else Criterion.near: 1});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), now = app.now(), offered = offeredCriteria(c);
    final ranked = rankPlaces(c, g, day: app.forecast.firstOrNull, here: app.herePoint, now: now), any = offered.any((k) => (g.weights[k] ?? 0) > 0);
    int n(int level) => ranked.where((s) => s.level == level).length;
    return FormPage(
        title: widget.goal == null ? 'New goal' : 'Edit goal', collection: c,
        onSave: g.name.trim().isEmpty || !any ? null : () async {
          g.name = g.name.trim();
          final i = c.goals.indexWhere((x) => x.id == g.id);
          i < 0 ? c.goals.add(g) : c.goals[i] = g;
          app.saveSetup(c);
          if (g.notify) await askNotifications(context);
          if (context.mounted) Navigator.pop(context, (c.id, g.id));
        },
        children: [
          if (widget.goal == null && app.active.length > 1) ...[
            const Heading('Collection'),
            Picks([for (final x in app.active) Pick(x.name, icon: collectionIcon(x.icon), selected: x == c, onTap: () => setState(() {
              if (x == c) return;
              final name = g.name;
              c = x;
              g = _fresh()..name = name;
            }))]),
          ] else OwnerLine(c),
          Field(label: 'Name', hint: 'What are you after?', value: g.name, onChanged: (s) => setState(() => g.name = s)),
          const Heading('Which places'),
          if (g.tags.isEmpty) const Note('All places in this collection.') else TagChips(c, g.tags),
          const SizedBox(height: 10),
          SoftButton(g.tags.isEmpty ? 'Only places with certain tags' : 'Change tags', onPressed: () async {
            await pickTags(context, c, g.tags, includesUnder: true);
            setState(() {});
          }),
          const Heading('What makes a place good'),
          Rows([
            for (final k in offered)
              Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(k.label, style: const TextStyle(fontWeight: FontWeight.w500)),
                    Note(k.help),
                    const SizedBox(height: 8),
                    Segments<int>(options: {for (final (i, n) in importanceNames.indexed) i: n}, value: g.weights[k] ?? 0, onChanged: (i) => setState(() => i == 0 ? g.weights.remove(k) : g.weights[k] = i)),
                  ]))
          ]),
          const SizedBox(height: 8),
          const Note('If a “Must” is not met, the place rates low whatever else fits. The others decide the order.'),
          const Heading('With these settings, today'),
          Rows([ListTile(title: Text('${n(2)} high, ${n(1)} medium, ${n(0)} low'), subtitle: ranked.isEmpty ? null : Text('Best: ${ranked.first.place.name}'))]),
          const Heading('Notification'),
          Rows([SwitchListTile.adaptive(title: const Text('Tell me about good days'), subtitle: const Text('Around 18:00 the evening before'), value: g.notify, onChanged: (on) => setState(() => g.notify = on))]),
          if (g.notify) ...[
            const Heading('When at least one place has'),
            Segments<int>(options: {2: 'High ${levelWord(c)}', 1: 'Medium or high'}, value: g.minLevel, onChanged: (v) => setState(() => g.minLevel = v)),
            const SizedBox(height: 10),
            Segments<bool>(options: const {false: 'Any day', true: 'Weekends'}, value: g.weekendsOnly, onChanged: (v) => setState(() => g.weekendsOnly = v)),
          ],
          if (widget.goal != null) ...[
            const SizedBox(height: 24),
            SoftButton('Delete goal', color: danger, onPressed: () async {
              if (!await confirm(context, 'Delete ${widget.goal!.name}?', 'Its ranking and notifications stop. Your places stay.', 'Delete')) return;
              c.goals.removeWhere((x) => x.id == g.id);
              app.saveSetup(c);
              if (context.mounted) Navigator.pop(context);
            }),
          ],
        ]);
  }
}
