import 'models.dart';

/// Starting points for a new collection. Best conditions are not included:
/// they depend on the region and need a reliable source.
class Template {
  const Template(this.key, this.name, this.icon, this.color, this.categories, this.fields, this.tags);
  final String key, name, icon;
  final int color;
  final Map<String, String> categories;
  final Set<RecordedField> fields;

  /// key, name, category, parent
  final List<(String, String, String, String?)> tags;
}

const templates = [
  Template('mushrooms', 'Mushrooms', 'mushroom', 0xFF0D5C63,
      {'species': 'Species', 'condition': 'Condition', 'season': 'Season'},
      {RecordedField.weather, RecordedField.temperature, RecordedField.terrain, RecordedField.gps, RecordedField.amounts}, [
    ('chant', 'Chanterelle', 'species', null),
    ('gold', 'Golden chanterelle', 'species', 'chant'),
    ('white', 'White chanterelle', 'species', 'chant'),
    ('morel', 'Morel', 'species', null),
    ('king', 'King bolete', 'species', null),
    ('oyster', 'Oyster', 'species', null),
    ('damp', 'Damp', 'condition', null),
    ('spring', 'Spring', 'season', null),
    ('summer', 'Summer', 'season', null),
    ('fall', 'Fall', 'season', null),
  ]),
  Template('sights', 'Sightseeing', 'sight', 0xFF7A3B5E,
      {'type': 'Type', 'plan': 'Plan', 'good': 'Good for', 'cost': 'Cost'}, {}, [
    ('nature', 'Nature', 'type', null),
    ('falls', 'Waterfall', 'type', 'nature'),
    ('view', 'Viewpoint', 'type', 'nature'),
    ('historic', 'Historic', 'type', null),
    ('bridge', 'Covered bridge', 'type', 'historic'),
    ('museum', 'Museum', 'type', 'historic'),
    ('cafe', 'Café', 'type', null),
    ('want', 'Want to go', 'plan', null),
    ('been', 'Been there', 'plan', null),
    ('photo', 'Photos', 'good', null),
    ('kids', 'Kids', 'good', null),
    ('rainy', 'Rainy day', 'good', null),
    ('free', 'Free', 'cost', null),
    ('paid', 'Paid', 'cost', null),
  ]),
  Template('blank', 'Blank', 'star', 0xFF2F4B8F, {'general': 'General'}, {}, []),
];

const collectionColors = [0xFF0D5C63, 0xFF7A3B5E, 0xFF2F4B8F, 0xFF8A4B12, 0xFF3D6B2F];
const collectionIcons = ['mushroom', 'sight', 'cup', 'star', 'fish', 'camera'];

/// [starter] lists the category keys whose tags are wanted.
Collection fromTemplate(Template t, {String? name, Set<String>? starter}) {
  final categories = {for (final e in t.categories.entries) e.key: Category(id: newId(), name: e.value)};
  final wanted = t.tags.where((x) => starter == null || starter.contains(x.$3)).toList();
  final ids = {for (final x in wanted) x.$1: newId()};
  return Collection(
    id: newId(), name: name ?? t.name, icon: t.icon, color: t.color, fields: {...t.fields},
    categories: categories.values.toList(),
    tags: [for (final x in wanted) Tag(id: ids[x.$1]!, name: x.$2, categoryId: categories[x.$3]!.id, parentId: ids[x.$4])],
    goals: [
      if (t.key == 'mushrooms')
        Goal(id: newId(), name: 'Find mushrooms', weights: {Criterion.conditions: 3, Criterion.past: 2, Criterion.terrain: 1, Criterion.rested: 1, Criterion.near: 1}),
      if (t.key == 'sights')
        Goal(id: newId(), name: 'New places to see', tags: {?ids['want']}, weights: {Criterion.untried: 3, Criterion.conditions: 2, Criterion.near: 1}, weekendsOnly: true),
    ],
  );
}
