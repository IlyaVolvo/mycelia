import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mycelia/core/models.dart';
import 'package:mycelia/main.dart';
import 'package:mycelia/services/native.dart';
import 'package:mycelia/ui/common.dart';
import 'package:mycelia/ui/map.dart';

import 'support/sample.dart';

/// Set SHOTS to a folder to save a picture of each screen there.
final shots = Platform.environment['SHOTS'];

Future<void> loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT']!;
  Future<void> font(String family, List<String> files) async {
    final l = FontLoader(family);
    for (final f in files) {
      l.addFont(File('$root/bin/cache/artifacts/material_fonts/$f').readAsBytes().then((b) => ByteData.view(b.buffer)));
    }
    await l.load();
  }

  final text = ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf'];
  for (final f in ['Roboto', 'CupertinoSystemText', 'CupertinoSystemDisplay', '.SF UI Text', '.SF UI Display', 'FlutterTest']) {
    await font(f, text);
  }
  await font('MaterialIcons', ['MaterialIcons-Regular.otf']);
}

void _repaint(Element e) {
  e.renderObject?.markNeedsPaint();
  e.visitChildren(_repaint);
}

void main() {
  setUpAll(() async {
    mapTilesEnabled = false;
    await loadFonts();
  });

  Future<void> start(WidgetTester t, dynamic s, {Size size = const Size(390, 844), double text = 1}) async {
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);
    await t.pumpWidget(MyceliaApp(s.app));
    await t.pumpAndSettle();
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (shots == null) return;
    debugDisableShadows = false;
    t.binding.rootElement!.visitChildren(_repaint);
    await t.pump();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile(Uri.file('$shots/$name.png')));
    debugDisableShadows = true;
    t.binding.rootElement!.visitChildren(_repaint);
    await t.pump();
  }

  Finder finder(Object what) => what is Finder ? what : (what is IconData ? find.byIcon(what) : find.text(what as String));

  /// Scrolls the front list down, then up, until [f] can be tapped.
  Future<void> reveal(WidgetTester t, Finder f) async {
    for (final dy in [for (var i = 0; i < 20; i++) -300.0, for (var i = 0; i < 40; i++) 300.0]) {
      if (f.evaluate().isNotEmpty) return;
      final lists = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).hitTestable();
      if (lists.evaluate().isEmpty) break;
      // Text fields scroll too; the tallest one is the page.
      final page = lists.evaluate().reduce((a, b) => a.size!.height >= b.size!.height ? a : b);
      await t.drag(find.byElementPredicate((e) => e == page), Offset(0, dy), warnIfMissed: false);
      await t.pumpAndSettle();
    }
    expect(f, findsWidgets);
  }

  Future<void> tap(WidgetTester t, Object what) async {
    final f = finder(what).hitTestable();
    await reveal(t, f);
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

  Future<void> see(WidgetTester t, String text) => reveal(t, find.textContaining(text));

  testWidgets('first launch to the first place and rule', (t) async {
    final s = sampleApp(empty: true);
    s.native
      ..access = LocationAccess.notAsked
      ..notify = false;
    await start(t, s);
    await shot(t, '01-welcome');
    await tap(t, 'Continue');
    await shot(t, '02-first-collection');
    await tap(t, 'Create collection');
    expect(s.app.collections.single.active, isTrue);
    await see(t, 'No places yet');
    await tap(t, Icons.add);
    await tap(t, 'Where I am now');
    await t.enterText(find.byType(TextField).first, 'Fern Gully');
    await t.pumpAndSettle();
    expect(t.widget<TextButton>(find.widgetWithText(TextButton, 'Save')).onPressed, isNull, reason: 'needs a tag');
    await tap(t, 'Add tags');
    await shot(t, '03-tags');
    await tap(t, 'Oyster');
    await tap(t, 'Done');
    await tap(t, 'A lot');
    await shot(t, '04-new-place');
    await tap(t, 'Save');
    final p = s.app.collections.single.places.single;
    expect((p.name, p.visits.single.amounts.values.single, p.visits.single.conditions.weather, p.altitude), ('Fern Gully', 2, 'Cloudy', 385.0));

    await tap(t, 'Alerts');
    await see(t, 'No rules yet');
    await tap(t, 'Create a rule');
    await tap(t, 'Choose tags');
    await tap(t, 'Oyster');
    await tap(t, 'Done');
    await see(t, 'Matches 1 place');
    await shot(t, '05-rule');
    await tap(t, 'Save');
    await see(t, 'Get alerts with the app closed');
    await tap(t, 'Allow alerts');
    expect(s.native.targets.single['title'], 'Fern Gully');
    expect(find.text('Oyster'), findsWidgets);
    await see(t, 'Fern Gully');
    expect(t.takeException(), isNull);
  });

  testWidgets('map: preview, label, log a visit, filter', (t) async {
    final s = sampleApp(both: true);
    await start(t, s);
    await shot(t, '10-map');
    await see(t, '3 matches nearby');
    await t.longPress(find.bySemanticsLabel('Chanterelle Ridge'));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Big patch, north side'), findsOneWidget);
    await shot(t, '11-label');
    await t.pumpAndSettle(const Duration(seconds: 2));
    await t.tap(find.bySemanticsLabel('Chanterelle Ridge'));
    await t.pumpAndSettle();
    await shot(t, '12-preview');
    await tap(t, 'Log visit');
    await tap(t, 'Few');
    await shot(t, '13-log');
    await tap(t, 'Save visit');
    final p = s.app.collections.first.place('ridge')!;
    expect((p.visits.length, p.newestVisits.first.amounts['gold'], p.newestVisits.first.conditions.source), (4, 1, ConditionSource.service));
    await tap(t, 'Details');
    await shot(t, '14-place');
    await see(t, 'found on 3 of 4');
    await t.pageBack();
    await t.pumpAndSettle();
    await tap(t, Icons.close);
    await tap(t, find.widgetWithText(Pick, 'Filter'));
    await tap(t, 'Chanterelle');
    await shot(t, '15-filter');
    await tap(t, 'Show 3 places');
    await see(t, 'Filter · 1');
    await tap(t, find.widgetWithText(Pick, 'Clear'));
    expect(s.app.collections.first.filter.count, 0);
    expect(t.takeException(), isNull);
  });

  testWidgets('explore, then add a past outing', (t) async {
    final s = sampleApp();
    await start(t, s);
    await tap(t, 'Explore');
    await tap(t, 'Start now');
    await see(t, 'Chanterelle Ridge');
    await tap(t, 'Log visit');
    await tap(t, 'Save visit');
    await see(t, 'Hemlock Bench');
    await shot(t, '20-exploring');
    await tap(t, 'Finish');
    await tap(t, 'Rain');
    await shot(t, '21-finish');
    await tap(t, 'Save');
    final v = s.app.collections.first.place('ridge')!.newestVisits.first;
    expect((v.conditions.weather, v.needsDetails), ('Rain', true));

    await t.pumpAndSettle(const Duration(seconds: 4));
    await tap(t, 'Explore');
    await tap(t, 'Add a past exploration');
    await tap(t, 'Year only');
    await tap(t, 'Choose places');
    await tap(t, 'Old Mill Track');
    await tap(t, 'Done');
    await tap(t, 'A lot');
    await shot(t, '22-past');
    await tap(t, 'Save');
    final w = s.app.collections.first.place('mill')!.newestVisits.first;
    expect((w.precision, w.amounts['gold'], w.conditions.source), (DatePrecision.year, 2, ConditionSource.none));
    expect(t.takeException(), isNull);
  });

  testWidgets('suggest, best places and goals', (t) async {
    final s = sampleApp(both: true);
    await start(t, s);
    await tap(t, 'Suggest');
    await see(t, 'What is good today?');
    await shot(t, '30-suggest');
    await tap(t, 'Chanterelle');
    await shot(t, '31-suggestion');
    await see(t, 'What your visits show');
    await t.pageBack();
    await t.pumpAndSettle();
    await tap(t, 'Best places');
    await see(t, 'High chance');
    await shot(t, '32-best-places');
    await tap(t, '21');
    await see(t, 'Where is best on Wed?');
    expect(find.text('High chance'), findsNothing);
    await tap(t, '18');
    await tap(t, 'Old Mill Track');
    await shot(t, '33-why');
    await see(t, 'everything fits');
    await tap(t, 'Edit goal');
    await shot(t, '34-goal');
    await tap(t, 'Weekends');
    await tap(t, 'Save');
    expect(s.app.collections.first.goals.single.weekendsOnly, isTrue);
    await t.pageBack();
    await t.pumpAndSettle();
    await tap(t, 'Change conditions');
    await tap(t, 'Apr');
    await tap(t, 'Done');
    await see(t, 'Where is best then?');
    await see(t, 'Back to the forecast');
    expect(t.takeException(), isNull);
  });

  testWidgets('library: tags, best conditions, collections', (t) async {
    final s = sampleApp(), c = s.app.collections.first;
    await start(t, s);
    await tap(t, 'Library');
    await shot(t, '40-library');
    await tap(t, 'Mushrooms');
    await shot(t, '41-collection');
    await tap(t, 'Tags');
    await tap(t, find.byTooltip('Show tags under Chanterelle'));
    await shot(t, '42-tag-tree');
    await tap(t, find.byTooltip('Add a tag under Golden chanterelle'));
    await t.enterText(find.byType(TextField).first, 'Rainbow');
    await t.pumpAndSettle();
    await tap(t, 'Save');
    expect(c.path(c.tags.firstWhere((x) => x.name == 'Rainbow').id), 'Chanterelle › Golden chanterelle › Rainbow');
    await tap(t, 'Morel');
    await tap(t, 'Best conditions');
    await tap(t, 'Fill in from my finds');
    await shot(t, '43-best-conditions');
    await tap(t, 'Save');
    expect(c.tag('morel')!.best!.months, {5});
    await tap(t, 'Cancel');
    await t.pageBack();
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    await tap(t, 'Sightseeing');
    await tap(t, 'Edit');
    await tap(t, 'Delete collection');
    await see(t, '1 place, 2 tags, 1 alert rule');
    await tap(t, 'Delete');
    expect(s.app.collections.map((x) => x.name), ['Mushrooms']);
    expect(t.takeException(), isNull);
  });

  testWidgets('notifications open the right screen', (t) async {
    final s = sampleApp();
    await start(t, s);
    s.native.opened!('mush|bench');
    await t.pumpAndSettle();
    await see(t, 'Hemlock Bench');
    s.native.opened!('day|mush|g1|2026-10-19');
    await t.pumpAndSettle();
    await see(t, 'Where is best on Mon?');
    s.native.opened!('gone|gone');
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('works without location, forecast or active collections', (t) async {
    final s = sampleApp();
    s.native.access = LocationAccess.off;
    s.weather.offline = true;
    await start(t, s);
    await see(t, 'Location is off');
    await tap(t, 'Suggest');
    await see(t, 'No forecast right now');
    await tap(t, 'Best places');
    await see(t, 'Not known: conditions that day');
    await tap(t, 'Alerts');
    await see(t, 'Alerts cannot work without it');
    await shot(t, '50-location-off');
    s.app.setActive(s.app.collections.first, false);
    await t.pumpAndSettle();
    await tap(t, 'Map');
    await see(t, 'No collection is active');
    expect(t.takeException(), isNull);
  });

  // Layout errors fail a test, so visiting each tab is enough.
  for (final (name, size, text) in [('a small phone', const Size(320, 568), 1.0), ('large text', const Size(390, 844), 1.6)]) {
    testWidgets('fits on $name', (t) async {
      final s = sampleApp(both: true);
      await start(t, s, size: size, text: text);
      for (final tab in ['Suggest', 'Alerts', 'Library', 'Map']) {
        await tap(t, tab);
        if (tab == 'Suggest') await tap(t, 'Best places');
        await shot(t, '60-${name.replaceAll(' ', '-')}-$tab');
        expect(t.takeException(), isNull, reason: tab);
      }
      await t.tap(find.bySemanticsLabel('Chanterelle Ridge'));
      await t.pumpAndSettle();
      await tap(t, 'Details');
      await tap(t, 'Log visit');
      expect(t.takeException(), isNull);
      expect(find.byType(SheetTitle), findsWidgets);
    });
  }
}
