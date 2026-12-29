import 'package:flutter/material.dart';

import '../app_state.dart';
import '../core/logic.dart';
import '../core/models.dart';
import '../services/native.dart';
import 'best_places.dart';
import 'common.dart';
import 'map.dart';
import 'place.dart';
import 'tags.dart';

class AlertsTab extends StatelessWidget {
  const AlertsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), near = app.nearby, hasRules = app.active.any((c) => c.rules.isNotEmpty);
    final off = app.collections.where((c) => !c.active).toList(), goals = [for (final c in app.active) for (final g in c.goals) (c, g)];
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
      Row(children: [
        const Expanded(child: BigTitle('Alerts', size: 32)),
        IconButton.filled(tooltip: 'New alert rule', onPressed: app.collections.isEmpty ? null : () => openPage<void>(context, RuleForm(collection: app.active.firstOrNull ?? app.collections.first)), icon: const Icon(Icons.add)),
      ]),
      const SizedBox(height: 10),
      if (hasRules) accessBanner(context, app),
      const Heading('Nearby now'),
      Rows([
        if (near.isEmpty) const ListTile(title: Text('Nothing in range'), subtitle: Text('Matches show here as you move')),
        for (final t in near) PlaceTile(t.collection, t.place, subtitle: '${awayText(app, t.place)} · ${t.rules.map((r) => r.name).join(', ')}'),
      ]),
      for (final c in app.active) ...[
        if (app.active.length > 1) Padding(padding: const EdgeInsets.only(top: 18, bottom: 8), child: OwnerLine(c)) else const Heading('Rules'),
        if (c.rules.isEmpty)
          Card(
              child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    const Text('No rules yet', style: TextStyle(fontWeight: FontWeight.w600)),
                    const Note('Choose tags and a distance. You will be told when a matching place is close.'),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: () => openPage<void>(context, RuleForm(collection: c)), child: const Text('Create a rule')),
                  ])))
        else
          Rows([
            for (final r in c.rules)
              ListTile(
                  title: Text(r.name), subtitle: Text('${r.tags.map((t) => c.tag(t)?.name).nonNulls.join(', ')}\nWithin ${distanceText(r.radius)} · ${count(rulePlaces(c, r).length, 'place')}'),
                  onTap: () => openPage<void>(context, RuleForm(collection: c, rule: r)),
                  trailing: Switch.adaptive(
                      value: r.enabled,
                      onChanged: (on) {
                        r.enabled = on;
                        app.saveSetup(c);
                      }))
          ]),
      ],
      if (goals.isNotEmpty) ...[
        const Heading('Good days'),
        Rows([for (final (c, g) in goals) _goalRow(context, app, c, g)]),
        const SizedBox(height: 8),
        const Note('Sent the evening before, wherever you are. The rules above work when you are near a place. Open the app every few days to keep the forecast fresh.'),
      ],
      if (off.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 18), child: Note('Not active, so no alerts: ${off.map((c) => c.name).join(', ')}')),
    ]);
  }

  Widget _goalRow(BuildContext context, AppState app, Collection c, Goal g) {
    final tomorrow = app.forecast.where((d) => d.date!.isAfter(app.now())).toList();
    final next = goodDays(c, g, tomorrow, here: app.herePoint, now: app.now()).firstOrNull;
    final level = '${g.minLevel == 2 ? 'High' : 'Medium or high'} ${levelWord(c)}${g.weekendsOnly ? ', weekends' : ''}';
    return ListTile(
        title: Text(g.name),
        subtitle: Text(!g.notify ? 'Off' : app.forecast.isEmpty ? level : '$level · ${next == null ? 'no good day in the forecast' : 'next: ${weekday(next.$1.date!)} ${next.$1.date!.day}'}'),
        onTap: () => openPage<void>(context, GoalForm(collection: c, goal: g)),
        trailing: Switch.adaptive(
            value: g.notify,
            onChanged: (on) async {
              g.notify = on;
              app.saveSetup(c);
              if (on) await askNotifications(context);
            }));
  }
}

/// The one thing that keeps alerts from working, if any.
Widget accessBanner(BuildContext context, AppState app) => switch (app.access) {
      LocationAccess.off || LocationAccess.notAsked => Banner2('Location is off.', 'Alerts cannot work without it.', action: 'Fix', onAction: () => askLocation(context)),
      LocationAccess.whileUsing => Banner2('Alerts work only while the app is open.', 'Allow location “Always” to get them in your pocket.', action: 'Allow Always', onAction: () => openPage<void>(context, const AlwaysPage())),
      LocationAccess.always => app.notifications ? const SizedBox() : Banner2('Notifications are off.', 'Matches appear here, but you will not be told.', action: 'Fix', onAction: () => askNotifications(context)),
    };

Future<void> askLocation(BuildContext context) async {
  final app = AppScope.read(context);
  if (app.access == LocationAccess.notAsked) {
    await app.native.requestWhileUsing();
    await app.refreshAccess();
  } else if (app.access == LocationAccess.off) {
    await app.native.openSettings();
  }
}

/// iOS asks once; after a refusal only Settings can change it.
Future<void> askNotifications(BuildContext context) async {
  final app = AppScope.read(context);
  if (app.notifications) return;
  final ok = await app.native.requestNotifications();
  await app.refreshAccess();
  if (!ok && context.mounted && await confirm(context, 'Notifications are off', 'Turn them on for Mycelia in Settings.', 'Open Settings')) await app.native.openSettings();
  if (ok) await app.refreshForecast(force: true);
}

class AlwaysPage extends StatelessWidget {
  const AlwaysPage({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
        body: SafeArea(
            child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Spacer(),
                  const Icon(Icons.notifications_active_outlined, size: 72, color: teal),
                  const SizedBox(height: 24),
                  const BigTitle('Get alerts with the app closed'),
                  const SizedBox(height: 12),
                  const Text('To tell you when you are near a place, Mycelia needs location set to “Always”, plus notifications.', style: TextStyle(height: 1.45)),
                  const SizedBox(height: 10),
                  const Note('Alerts are worked out on this phone. If you skip this, matches still show while the app is open.'),
                  const Spacer(),
                  FilledButton(
                      onPressed: () async {
                        await app.native.requestNotifications();
                        final got = await app.native.requestAlways();
                        await app.refreshAccess();
                        if (!context.mounted) return;
                        if (got != LocationAccess.always && await confirm(context, 'One more step', 'In Settings, open Location and choose “Always”.', 'Open Settings')) await app.native.openSettings();
                        if (context.mounted) Navigator.pop(context);
                      },
                      child: const Text('Allow alerts')),
                  const SizedBox(height: 8),
                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Not now')),
                ]))));
  }
}

class RuleForm extends StatefulWidget {
  const RuleForm({super.key, required this.collection, this.rule, this.tags = const {}});
  final Collection collection;
  final AlertRule? rule;
  final Set<String> tags;
  @override
  State<RuleForm> createState() => _RuleFormState();
}

class _RuleFormState extends State<RuleForm> {
  late Collection c = widget.collection;
  late final AlertRule r = widget.rule?.copy() ?? AlertRule(id: newId(), name: '', tags: {...widget.tags});
  static const _steps = [200, 300, 500, 750, 1000, 1500, 2000, 3000, 4000, 5000];

  String get _auto => r.tags.map((t) => c.tag(t)?.name).nonNulls.join(', ');

  Future<void> _save() async {
    final app = AppScope.read(context);
    r.name = r.name.trim().isEmpty ? _auto : r.name.trim();
    final i = c.rules.indexWhere((x) => x.id == r.id);
    i < 0 ? c.rules.add(r) : c.rules[i] = r;
    app.saveSetup(c);
    final nav = Navigator.of(context), ask = app.access != LocationAccess.always || !app.notifications;
    toast(context, 'Rule saved');
    // Asked only once there is a rule that needs it.
    if (ask && widget.rule == null) {
      await nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => const AlwaysPage()));
    } else {
      nav.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), places = rulePlaces(c, r);
    var step = _steps.indexWhere((s) => s >= r.radius);
    if (step < 0) step = _steps.length - 1;
    return FormPage(title: widget.rule == null ? 'New rule' : 'Edit rule', collection: c, onSave: r.tags.isEmpty ? null : _save, children: [
      if (widget.rule == null && app.active.length > 1) ...[
        const Heading('Collection'),
        Picks([for (final x in app.active) Pick(x.name, icon: collectionIcon(x.icon), selected: x == c, onTap: () => setState(() { if (x != c) r.tags.clear(); c = x; }))]),
      ] else OwnerLine(c),
      Field(label: 'Name', hint: _auto.isEmpty ? 'Rule name' : _auto, value: r.name, onChanged: (s) => r.name = s),
      const Heading('Alert me near places tagged'),
      if (r.tags.isNotEmpty) ...[TagChips(c, r.tags), const SizedBox(height: 10)],
      SoftButton(r.tags.isEmpty ? 'Choose tags' : 'Change tags', onPressed: () async {
        await pickTags(context, c, r.tags, includesUnder: true);
        setState(() {});
      }),
      const SizedBox(height: 8),
      const Note('Any of the tags within a category, and every category you use. A tag includes everything under it.'),
      Heading('Distance · ${distanceText(r.radius)}'),
      Slider(value: step.toDouble(), max: _steps.length - 1, divisions: _steps.length - 1, label: distanceText(r.radius), semanticFormatterCallback: (v) => distanceText(_steps[v.round()].toDouble()), onChanged: (v) => setState(() => r.radius = _steps[v.round()].toDouble())),
      const Note('Alerts are approximate, and can arrive late with a weak signal or a short distance.'),
      Heading('Matches ${count(places.length, 'place')}'),
      if (places.isNotEmpty) MiniMap(height: 200, radius: r.radius, places: [for (final p in places) (p.latitude, p.longitude)]) else Note(r.tags.isEmpty ? 'Choose tags to see which places match.' : 'No places yet. New ones with these tags are covered automatically.'),
      if (widget.rule != null) ...[
        const SizedBox(height: 24),
        SoftButton('Delete rule', color: danger, onPressed: () async {
          if (!await confirm(context, 'Delete ${r.name}?', 'You will no longer be told about these places. The places stay.', 'Delete')) return;
          c.rules.removeWhere((x) => x.id == r.id);
          app.saveSetup(c);
          if (context.mounted) Navigator.pop(context);
        }),
      ],
    ]);
  }
}
