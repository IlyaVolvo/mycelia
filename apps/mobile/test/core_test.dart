import 'package:flutter_test/flutter_test.dart';
import 'package:mycelia/core/logic.dart';
import 'package:mycelia/core/models.dart';

import 'support/sample.dart';

void main() {
  final c = mushrooms();
  List<String> match(Set<String> tags) => [for (final p in c.places) if (matchesTags(c, p.tags, tags)) p.id];

  group('tag matching', () {
    test('a tag includes everything under it, but not the other way', () {
      expect(match({'chant'}), ['ridge', 'bench', 'mill']);
      expect(match({'gold'}), ['ridge', 'mill']);
      expect(match({'pacific'}), isEmpty);
    });
    test('any within a category, all categories', () {
      expect(match({'chant', 'morel'}), ['ridge', 'bench', 'mill', 'cedar']);
      expect(match({'chant', 'morel', 'fall'}), ['ridge', 'bench']);
    });
    test('nothing chosen matches all; only deleted tags match none', () {
      expect(match({}).length, 4);
      expect(match({'gone'}), isEmpty);
    });
    test('a loop in the tree does not hang', () {
      final x = Collection(id: 'x', name: 'x', tags: [Tag(id: 'a', name: 'a', categoryId: 'k', parentId: 'b'), Tag(id: 'b', name: 'b', categoryId: 'k', parentId: 'a')]);
      expect(x.lineage('a').length, 2);
    });
  });

  test('filter parts must hold for the same visit', () {
    final p = c.place('ridge')!;
    bool f(PlaceFilter f) => matchesFilter(c, p, f, now: today);
    expect(f(PlaceFilter(weather: {'Rain'}, temperature: 'mild')), isTrue);
    expect(f(PlaceFilter(weather: {'Rain'}, temperature: 'warm')), isFalse);
    expect(f(PlaceFilter(weather: {'Sunny'}, dates: '30')), isFalse);
    expect(matchesFilter(c, p, PlaceFilter(), query: 'big patch'), isTrue);
    expect(matchesFilter(c, p, PlaceFilter(), query: 'hemlocks'), isTrue);
  });

  test('alerts use enabled rules, active collections and places that are not muted', () {
    final a = mushrooms(), b = sights();
    expect(alertTargets([a, b]).map((t) => t.place.id), ['ridge', 'bench']);
    b.active = true;
    a.place('ridge')!.muted = true;
    a.rules.add(AlertRule(id: 'r3', name: 'Wide', tags: {'chant'}, radius: 2000));
    final t = alertTargets([a, b]);
    expect(t.map((x) => x.place.id), ['bench', 'mill', 'cedarfalls']);
    expect(t.first.radius, 2000);
    expect(t.first.toMap()['body'], 'Mushrooms · Fall gold, Wide');
  });

  group('best conditions', () {
    final chant = c.tag('chant')!.best!;
    test('levels', () {
      expect(week.map((d) => dayLevel(chant, d)), [2, 2, 2, 0, 1, 2, 2]);
    });
    test('out of season is never fair', () => expect(dayLevel(chant, DayConditions(month: 3, conditions: wx('Cloudy', 12, 14))), 0));
    test('an unknown part keeps a day from being good', () {
      expect(dayLevel(chant, DayConditions(month: 10, conditions: Conditions(temperature: 12))), 1);
      expect(dayLevel(BestConditions(afterRain: true), DayConditions(month: 10, conditions: Conditions())), isNull);
    });
    test('a single part that fails is not fair', () => expect(dayLevel(BestConditions(weather: {'Sunny'}), week.first), 0));
    test('a tag uses the nearest parent', () => expect(bestFor(c, 'pacific'), same(chant)));
    test('learning from visits', () {
      final b = learnFrom(c, 'chant', BestConditions(weather: {'Fog'}));
      expect(b.months, {10});
      expect((b.ranges['temperature']!.low, b.ranges['temperature']!.high), (8, 14));
      expect(b.afterRain, isTrue);
      expect(b.terrain, {'Conifer forest'});
      expect(b.weather, {'Fog'});
    });
  });

  group('best places', () {
    const here = (45.0, -90.0);
    PlaceScore score(String id, Goal g, {DayConditions? d}) => scorePlace(c, g, c.place(id)!, day: d, here: here, now: today);
    final g = c.goals.first;
    test('ranks by criteria, with weather as a limit', () {
      final r = rankPlaces(c, g, day: week.first, here: here, now: today);
      expect(r.map((s) => (s.place.id, s.level)), [('mill', 2), ('bench', 1), ('ridge', 1)]);
      expect(rankPlaces(c, g, day: week[3], here: here, now: today).every((s) => s.level == 0), isTrue);
    });
    test('an unknown important criterion keeps a place below high', () {
      expect(score('bench', g, d: week.first).missing, [Criterion.past]);
      expect(score('mill', g).level, 1);
      expect(score('mill', g).missing, [Criterion.conditions]);
    });
    test('only musts', () {
      expect(score('bench', Goal(id: 'x', name: 'x', weights: {Criterion.untried: 3})).level, 2);
      expect(score('ridge', Goal(id: 'x', name: 'x', weights: {Criterion.untried: 3})).level, 0);
    });
    test('good days respect weekends', () {
      expect(goodDays(c, g, week, here: here, now: today).map((d) => d.$1.date!.day), [18, 19, 20, 23, 24]);
      expect(goodDays(c, g.copy()..weekendsOnly = true, week, here: here, now: today).map((d) => d.$1.date!.day), [18, 24]);
    });
  });

  test('text', () {
    expect(distanceText(347), '350 m');
    expect(distanceText(1000), '1 km');
    expect(distanceText(2460), '2.5 km');
    expect(monthsText({8, 9, 10, 11}), 'Aug to Nov');
    expect(monthsText({4, 5, 10}), 'Apr, May, Oct');
    expect(rainLevel(4.9), 0);
    expect(rainLevel(25), 2);
  });
}
