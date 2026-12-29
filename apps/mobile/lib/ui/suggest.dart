import 'package:flutter/material.dart';

import '../app_state.dart';
import '../core/logic.dart';
import '../core/models.dart';
import 'best_places.dart';
import 'common.dart';
import 'place.dart';
import 'visit.dart';

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
String weekday(DateTime d) => _days[d.weekday - 1];

/// The chosen day, shared by both views of the tab and the pages they open.
class DayChoice extends ChangeNotifier {
  DateTime? date;

  /// Conditions entered by the user instead of a forecast.
  DayConditions? own;
  bool places = false;
  (String, String)? goal;

  void set(void Function() change) {
    change();
    notifyListeners();
  }

  DayConditions? resolve(AppState app) {
    if (own != null) return own;
    bool same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
    final n = app.now(), upcoming = app.forecast.where((d) => !d.date!.isBefore(DateTime(n.year, n.month, n.day)));
    return upcoming.where((d) => date != null && same(d.date!, date!)).firstOrNull ?? upcoming.firstOrNull;
  }

  String title(AppState app) {
    final d = resolve(app)?.date, n = app.now();
    return own != null ? 'then' : d == null || (d.day == n.day && d.month == n.month) ? 'today' : 'on ${weekday(d)}';
  }
}

class SuggestTab extends StatelessWidget {
  const SuggestTab(this.choice, {super.key, required this.showOnMap});
  final DayChoice choice;
  final void Function(Collection c, Set<String> tags) showOnMap;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
        listenable: choice,
        builder: (context, _) {
          final day = choice.resolve(app), n = app.now();
          final days = app.forecast.where((d) => !d.date!.isBefore(DateTime(n.year, n.month, n.day))).toList();
          final goal = currentGoal(app, choice);
          return RefreshIndicator(
              onRefresh: () => app.refreshForecast(force: true),
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
                BigTitle('${choice.places ? 'Where is best' : 'What is good'} ${choice.title(app)}?', size: 30),
                const SizedBox(height: 12),
                Segments<bool>(options: const {false: 'What to go for', true: 'Best places'}, value: choice.places, onChanged: (v) => choice.set(() => choice.places = v)),
                const SizedBox(height: 12),
                if (choice.own == null && days.isNotEmpty)
                  SizedBox(
                      height: 26 + MediaQuery.textScalerOf(context).scale(62),
                      child: ListView(scrollDirection: Axis.horizontal, children: [
                        for (final d in days)
                          _DayButton(d,
                              selected: d == day,
                              good: choice.places ? goal != null && rankPlaces(goal.$1, goal.$2, day: d, here: app.herePoint, now: n).any((s) => s.level == 2) : tagIdeas(app.active, d).any((x) => x.level == 2),
                              onTap: () => choice.set(() => choice.date = d.date)),
                      ])),
                const SizedBox(height: 8),
                if (day != null)
                  Rows([
                    ListTile(
                        title: Text(conditionsText(day.conditions, full: true)),
                        subtitle: Text(choice.own != null ? 'Conditions you entered, ${monthNames[day.month - 1]}' : _age(app))),
                    Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => _change(context, day), child: const Text('Change conditions'))),
                  ])
                else
                  Card(
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            const Text('No forecast right now', style: TextStyle(fontWeight: FontWeight.w600)),
                            Note(app.here == null ? 'It needs your location. You can also enter the conditions yourself.' : 'Enter the conditions yourself and suggestions work without a signal.'),
                            const SizedBox(height: 12),
                            FilledButton(onPressed: () => _change(context, null), child: const Text('Enter conditions')),
                            if (app.here != null) TextButton(onPressed: () => app.refreshForecast(force: true), child: const Text('Try again')),
                          ]))),
                if (choice.own != null) Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => choice.set(() => choice.own = null), child: Text(days.isEmpty ? 'Clear' : 'Back to the forecast'))),
                if (choice.places) BestPlacesView(choice, day, showOnMap: showOnMap) else ..._tags(context, app, day),
                if (choice.own == null && days.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 16), child: Note('Weather data by Open-Meteo.com')),
              ]));
        });
  }

  String _age(AppState app) {
    final h = app.forecastAt == null ? 0 : app.now().difference(app.forecastAt!).inHours;
    return h < 6 ? 'From the forecast' : 'From a forecast ${h < 48 ? '$h hours' : '${h ~/ 24} days'} old';
  }

  List<Widget> _tags(BuildContext context, AppState app, DayConditions? day) {
    const how = Note('Based on the best conditions saved for each tag. Set them in the Library: collection, Tags, then a tag.');
    if (day == null) return const [];
    final ideas = tagIdeas(app.active, day);
    if (ideas.isEmpty) {
      return const [Heading('Worth going for'), Rows([ListTile(title: Text('No tag has best conditions yet'), subtitle: Text('Say when a tag is at its best, or fill it in from your visits.'))]), SizedBox(height: 10), how];
    }
    Widget row(TagIdea x) => ListTile(
        leading: CollectionTile(x.collection, size: 32), title: Text(x.tag.name),
        subtitle: Text(x.level == 2 ? '${count(x.places, 'place')} to try' : x.parts.where((p) => p.ok != true).map((p) => p.ok == null ? '${p.name}: not known' : '${p.name}: best ${p.want}').join('. ')),
        trailing: LevelBadge(x.level, dayLevels[x.level]),
        onTap: () => openPage<void>(context, TagIdeaPage(x.collection, x.tag.id, choice, showOnMap: showOnMap)));
    final yes = ideas.where((x) => x.level > 0).toList(), no = ideas.where((x) => x.level == 0).toList();
    return [
      const Heading('Worth going for'),
      Rows([if (yes.isEmpty) const ListTile(title: Text('Nothing fits these conditions'), subtitle: Text('Try another day')), ...yes.map(row)]),
      if (no.isNotEmpty) ...[const Heading('Not now'), Rows([...no.map(row)])],
      const SizedBox(height: 12),
      how,
    ];
  }

  Future<void> _change(BuildContext context, DayConditions? from) async {
    final app = AppScope.read(context);
    var month = from?.month ?? app.now().month;
    final c = from?.conditions.copy() ?? Conditions();
    if (from == null) c.source = ConditionSource.user;
    final ok = await openSheet<bool>(context, (context) => StatefulBuilder(builder: (context, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SheetTitle('Conditions', onAction: () => Navigator.pop(context, true)),
          const Note('Try any day you like, or enter what you see outside.'),
          const Heading('Month'),
          Picks([for (var m = 1; m <= 12; m++) Pick(monthNames[m - 1], selected: month == m, onTap: () => set(() { month = m; c.source = ConditionSource.user; }))]),
          ConditionsEditor(collection: null, value: c, onChanged: () => set(() {})),
        ])));
    if (ok == true && c.source == ConditionSource.user) choice.set(() => choice.own = DayConditions(month: month, conditions: c));
  }
}

class _DayButton extends StatelessWidget {
  const _DayButton(this.day, {required this.selected, required this.good, required this.onTap});
  final DayConditions day;
  final bool selected, good;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
      button: true, selected: selected, label: '${weekday(day.date!)} ${day.date!.day}, ${conditionsText(day.conditions)}${good ? ', good' : ''}',
      child: ExcludeSemantics(
          child: GestureDetector(
              onTap: onTap,
              child: Container(
                  width: 56, margin: const EdgeInsets.only(right: 7),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(13), border: Border.all(color: selected ? teal : line, width: selected ? 2 : 1)),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(weekday(day.date!), style: const TextStyle(fontSize: 13)),
                    Text('${day.date!.day}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    Text(day.conditions.temperature == null ? '–' : '${day.conditions.temperature!.round()}°', style: const TextStyle(fontSize: 13)),
                    const SizedBox(height: 4),
                    Container(width: good ? 26 : 6, height: 5, decoration: BoxDecoration(color: good ? const Color(0xFF2F7D4A) : line, borderRadius: BorderRadius.circular(3))),
                  ])))));
}

/// One part of a comparison: fits, does not fit, or not known.
class CheckRow extends StatelessWidget {
  const CheckRow({super.key, required this.title, required this.text, required this.trailing, required this.value});
  final String title, text, trailing;

  /// 0 to 1, or null.
  final double? value;
  @override
  Widget build(BuildContext context) {
    final v = value, yes = v != null && v >= .7;
    return ListTile(
        leading: CircleAvatar(
            radius: 13, backgroundColor: v == null ? line : (yes ? good : softOrange),
            child: Icon(v == null ? Icons.question_mark : (yes ? Icons.check : (v >= .4 ? Icons.remove : Icons.close)), size: 16, color: v == null ? muted : (yes ? Colors.white : const Color(0xFF6B3A08)), semanticLabel: v == null ? 'Not known' : (yes ? 'Fits' : (v >= .4 ? 'Partly' : 'Does not fit')))),
        title: Text(title), subtitle: Text(text), trailing: Text(trailing, style: const TextStyle(fontSize: 14)));
  }
}

class TagIdeaPage extends StatelessWidget {
  const TagIdeaPage(this.collection, this.tagId, this.choice, {super.key, required this.showOnMap});
  final Collection collection;
  final String tagId;
  final DayChoice choice;
  final void Function(Collection c, Set<String> tags) showOnMap;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), c = collection, t = c.tag(tagId), b = t == null ? null : bestFor(c, tagId);
    if (t == null || b == null) return DetailPage(collection: c, children: const [Note('This tag has no best conditions.')]);
    final day = choice.resolve(app), parts = day == null ? <PartCheck>[] : checkParts(b, day);
    final days = app.forecast.where((d) => dayLevel(b, d) == 2).toList();
    // Untried places rank between good and poor results.
    double past(Place p) => pastResults(c, p, tagId)?.average ?? .8;
    int terrain(Place p) => b.terrain.contains(p.terrain) ? 1 : 0;
    final places = c.places.where((p) => matchesTags(c, p.tags, {tagId})).toList()
      ..sort((x, y) {
        final a = past(y).compareTo(past(x)), z = terrain(y) - terrain(x);
        return a != 0 ? a : (z != 0 ? z : (app.distanceTo(x) ?? 0).compareTo(app.distanceTo(y) ?? 0));
      });
    final found = visitsWith(c, tagId, found: true), none = visitsWith(c, tagId, found: false);
    return DetailPage(collection: c, children: [
      Row(children: [Expanded(child: BigTitle(t.name)), if (day != null) LevelBadge(dayLevel(b, day) ?? 0, dayLevels[dayLevel(b, day) ?? 0])]),
      OwnerLine(c),
      Heading('Why', action: 'Edit', onAction: () => openPage<void>(context, BestConditionsPage(c, c.lineage(tagId).firstWhere((x) => x.best != null)))),
      if (parts.isEmpty) const Note('No forecast right now.') else Rows([for (final p in parts) CheckRow(title: p.name, text: 'Best: ${p.want}', trailing: p.now, value: p.ok == null ? null : (p.ok! ? 1 : 0))]),
      if (app.forecast.isNotEmpty && choice.own == null) ...[
        const Heading('When, in the next 7 days'),
        Text(days.isEmpty ? 'No good day in the forecast.' : days.map((d) => '${weekday(d.date!)} ${d.date!.day}').join(', '), style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
      if (found.isNotEmpty) ...[
        const Heading('What your visits show'),
        Rows([ListTile(title: const Text('Found some'), subtitle: Text(summary(found))), if (none.isNotEmpty) ListTile(title: const Text('Found none'), subtitle: Text(summary(none)))]),
        if (found.length + none.length < 6) const Padding(padding: EdgeInsets.only(top: 8), child: Note('Only a few visits so far, so this is a hint, not a rule.')),
      ],
      const Heading('Where'),
      if (places.isEmpty) const Note('No places with this tag yet.') else ...[
        Rows([
          for (final p in places)
            PlaceTile(c, p, subtitle: [
              awayText(app, p),
              if (pastResults(c, p, tagId) case final r?) 'found on ${r.found} of ${count(r.visits, 'visit')}' else 'not tried yet',
              if (terrain(p) == 1) 'right terrain'
            ].join(' · '))
        ]),
        const SizedBox(height: 14),
        SoftButton('Show these on the map', onPressed: () => showOnMap(c, {tagId})),
      ],
      if (c.icon == 'mushroom') const Padding(padding: EdgeInsets.only(top: 18), child: Note('This says what is in season. It does not identify mushrooms or say whether they are safe to eat.')),
    ]);
  }

  /// Temperature, rain and humidity of a group of visits.
  static String summary(List<(Place, Visit)> visits) {
    String? range(String key, String unit) {
      final a = [for (final (_, v) in visits) ?v.conditions.value(key)]..sort();
      return a.isEmpty ? null : a.first == a.last ? '${num1(a.first)}$unit' : '${num1(a.first)} to ${num1(a.last)}$unit';
    }

    final rain = [for (final (_, v) in visits) ?v.conditions.rain], humidity = range('humidity', '%');
    final t = [?range('temperature', ' °C'), if (rain.isNotEmpty) 'rain before ${rain.where((r) => r > 0).length} of ${count(rain.length, 'visit')}', if (humidity != null) 'humidity $humidity'].join(' · ');
    return t.isEmpty ? 'No conditions recorded' : t;
  }
}

class BestConditionsPage extends StatefulWidget {
  const BestConditionsPage(this.collection, this.tag, {super.key});
  final Collection collection;
  final Tag tag;
  @override
  State<BestConditionsPage> createState() => _BestConditionsPageState();
}

class _BestConditionsPageState extends State<BestConditionsPage> {
  late BestConditions b = (widget.tag.best ?? bestFor(widget.collection, widget.tag.id) ?? BestConditions()).copy();
  int _version = 0;

  bool get _valid => b.ranges.values.every((r) => r.low == null || r.high == null || r.low! <= r.high!);

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), c = widget.collection, t = widget.tag, finds = visitsWith(c, t.id, found: true).length, none = visitsWith(c, t.id, found: false).length;
    void toggle<T>(Set<T> s, T v) => setState(() => s.remove(v) ? null : s.add(v));
    return FormPage(
        title: 'Best conditions', collection: c,
        onSave: !_valid ? null : () {
          b.ranges.removeWhere((_, r) => r.isEmpty);
          t.best = b.isEmpty ? null : b;
          app.saveSetup(c);
          Navigator.pop(context);
          toast(context, 'Best conditions saved');
        },
        children: [
          BigTitle(t.name, size: 24),
          const SizedBox(height: 6),
          const Note('Used by Suggest for this tag and the tags under it. Leave anything blank if it does not matter.'),
          if (finds > 0) ...[
            const SizedBox(height: 14),
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Text('Found on $finds of ${count(finds + none, 'visit')}', style: const TextStyle(fontWeight: FontWeight.w600)),
                      Note(finds < 3 ? 'Too few to be reliable. Treat the result as a guess.' : 'Fills in months, temperature, rain, humidity and terrain from the visits where you found some.'),
                      const SizedBox(height: 10),
                      SoftButton('Fill in from my finds', onPressed: () => setState(() { b = learnFrom(c, t.id, b); _version++; })),
                    ]))),
          ],
          const Heading('Months'),
          Picks([for (var m = 1; m <= 12; m++) Pick(monthNames[m - 1], selected: b.months.contains(m), onTap: () => toggle(b.months, m))]),
          for (final f in [temperatureField, ...extraFields]) ...[
            Heading('${f.name}, ${f.unit}'),
            Row(children: [
              Expanded(child: Field(key: ValueKey('${f.key} low $_version'), hint: 'From', number: true, value: b.ranges[f.key]?.low == null ? '' : num1(b.ranges[f.key]!.low!), onChanged: (s) => setState(() => b.ranges[f.key] = Range(parseNumber(s), b.ranges[f.key]?.high)))),
              const SizedBox(width: 10),
              Expanded(child: Field(key: ValueKey('${f.key} high $_version'), hint: 'To', number: true, value: b.ranges[f.key]?.high == null ? '' : num1(b.ranges[f.key]!.high!), onChanged: (s) => setState(() => b.ranges[f.key] = Range(b.ranges[f.key]?.low, parseNumber(s))))),
            ]),
            if (b.ranges[f.key] case final r? when r.low != null && r.high != null && r.low! > r.high!) const Padding(padding: EdgeInsets.only(top: 6), child: Text('“From” is higher than “To”.', style: TextStyle(color: danger, fontSize: 14))),
          ],
          const SizedBox(height: 16),
          Rows([SwitchListTile.adaptive(title: const Text('After rain'), subtitle: const Text('5 mm or more in the last 3 days'), value: b.afterRain, onChanged: (on) => setState(() => b.afterRain = on))]),
          const Heading('Weather on the day'),
          Picks([for (final w in weatherKinds) Pick(w, selected: b.weather.contains(w), onTap: () => toggle(b.weather, w))]),
          if (c.records(RecordedField.terrain)) ...[const Heading('Terrain'), Picks([for (final w in terrainKinds) Pick(w, selected: b.terrain.contains(w), onTap: () => toggle(b.terrain, w))])],
        ]);
  }
}
