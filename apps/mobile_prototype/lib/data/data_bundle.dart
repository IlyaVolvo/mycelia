import "dart:convert";

enum TaxonomyCategory { species, terrain, condition, season }

enum PlaceSourceType { gps, tap, exif, import }

class LocalGroup {
  const LocalGroup({required this.id, required this.name});

  final String id;
  final String name;

  Map<String, Object?> toJson() => {"id": id, "name": name};

  factory LocalGroup.fromJson(Map<String, dynamic> json) => LocalGroup(
        id: _string(json, "id"),
        name: _string(json, "name"),
      );
}

class LocalPlace {
  const LocalPlace({
    required this.id,
    required this.groupId,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.sourceType,
    this.description,
    this.observedDate,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
    this.version = 1,
  });

  final String id;
  final String groupId;
  final String name;
  final String? description;
  final String? observedDate;
  final double latitude;
  final double longitude;
  final PlaceSourceType sourceType;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;
  final int version;

  Map<String, Object?> toJson() => {
        "id": id,
        "groupId": groupId,
        "name": name,
        "description": description,
        "observedDate": observedDate,
        "latitude": latitude,
        "longitude": longitude,
        "sourceType": sourceType.name,
        "createdAt": createdAt?.toUtc().toIso8601String(),
        "updatedAt": updatedAt?.toUtc().toIso8601String(),
        "deletedAt": deletedAt?.toUtc().toIso8601String(),
        "version": version,
      };

  factory LocalPlace.fromJson(Map<String, dynamic> json) => LocalPlace(
        id: _string(json, "id"),
        groupId: _string(json, "groupId"),
        name: _string(json, "name"),
        description: json["description"] as String?,
        observedDate: json["observedDate"] as String?,
        latitude: _number(json, "latitude"),
        longitude: _number(json, "longitude"),
        sourceType: PlaceSourceType.values.byName(_string(json, "sourceType")),
        createdAt: _dateTime(json["createdAt"]),
        updatedAt: _dateTime(json["updatedAt"]),
        deletedAt: _dateTime(json["deletedAt"]),
        version: _integer(json, "version", fallback: 1),
      );
}

class LocalTaxonomyNode {
  const LocalTaxonomyNode({
    required this.id,
    required this.groupId,
    required this.name,
    required this.normalizedName,
    required this.category,
    required this.iconKey,
    this.parentId,
    this.color,
    this.isSystemStarter = false,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
    this.version = 1,
  });

  final String id;
  final String groupId;
  final String? parentId;
  final String name;
  final String normalizedName;
  final TaxonomyCategory category;
  final String iconKey;
  final String? color;
  final bool isSystemStarter;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;
  final int version;

  Map<String, Object?> toJson() => {
        "id": id,
        "groupId": groupId,
        "parentId": parentId,
        "name": name,
        "normalizedName": normalizedName,
        "category": category.name,
        "iconKey": iconKey,
        "color": color,
        "isSystemStarter": isSystemStarter,
        "createdAt": createdAt?.toUtc().toIso8601String(),
        "updatedAt": updatedAt?.toUtc().toIso8601String(),
        "deletedAt": deletedAt?.toUtc().toIso8601String(),
        "version": version,
      };

  factory LocalTaxonomyNode.fromJson(Map<String, dynamic> json) =>
      LocalTaxonomyNode(
        id: _string(json, "id"),
        groupId: _string(json, "groupId"),
        parentId: json["parentId"] as String?,
        name: _string(json, "name"),
        normalizedName: _string(json, "normalizedName"),
        category: TaxonomyCategory.values.byName(_string(json, "category")),
        iconKey: _string(json, "iconKey"),
        color: json["color"] as String?,
        isSystemStarter: json["isSystemStarter"] as bool? ?? false,
        createdAt: _dateTime(json["createdAt"]),
        updatedAt: _dateTime(json["updatedAt"]),
        deletedAt: _dateTime(json["deletedAt"]),
        version: _integer(json, "version", fallback: 1),
      );
}

class LocalPlaceTaxonomyTag {
  const LocalPlaceTaxonomyTag({
    required this.placeId,
    required this.taxonomyNodeId,
    this.createdAt,
    this.deletedAt,
    this.version = 1,
  });

  final String placeId;
  final String taxonomyNodeId;
  final DateTime? createdAt;
  final DateTime? deletedAt;
  final int version;

  Map<String, Object?> toJson() => {
        "placeId": placeId,
        "taxonomyNodeId": taxonomyNodeId,
        "createdAt": createdAt?.toUtc().toIso8601String(),
        "deletedAt": deletedAt?.toUtc().toIso8601String(),
        "version": version,
      };

  factory LocalPlaceTaxonomyTag.fromJson(Map<String, dynamic> json) =>
      LocalPlaceTaxonomyTag(
        placeId: _string(json, "placeId"),
        taxonomyNodeId: _string(json, "taxonomyNodeId"),
        createdAt: _dateTime(json["createdAt"]),
        deletedAt: _dateTime(json["deletedAt"]),
        version: _integer(json, "version", fallback: 1),
      );
}

class LocalSavedFilter {
  const LocalSavedFilter({
    required this.id,
    required this.groupId,
    required this.name,
    this.includeNodeIds = const [],
    this.excludeNodeIds = const [],
    this.dateFrom,
    this.dateTo,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String groupId;
  final String name;
  final List<String> includeNodeIds;
  final List<String> excludeNodeIds;
  final String? dateFrom;
  final String? dateTo;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;

  Map<String, Object?> toJson() => {
        "id": id,
        "groupId": groupId,
        "name": name,
        "criteria": {
          "includeNodeIds": [...includeNodeIds]..sort(),
          "excludeNodeIds": [...excludeNodeIds]..sort(),
          "dateFrom": dateFrom,
          "dateTo": dateTo,
        },
        "createdAt": createdAt?.toUtc().toIso8601String(),
        "updatedAt": updatedAt?.toUtc().toIso8601String(),
        "deletedAt": deletedAt?.toUtc().toIso8601String(),
      };

  factory LocalSavedFilter.fromJson(Map<String, dynamic> json) {
    final criteria = _object(json, "criteria");
    return LocalSavedFilter(
      id: _string(json, "id"),
      groupId: _string(json, "groupId"),
      name: _string(json, "name"),
      includeNodeIds: _strings(criteria, "includeNodeIds"),
      excludeNodeIds: _strings(criteria, "excludeNodeIds"),
      dateFrom: criteria["dateFrom"] as String?,
      dateTo: criteria["dateTo"] as String?,
      createdAt: _dateTime(json["createdAt"]),
      updatedAt: _dateTime(json["updatedAt"]),
      deletedAt: _dateTime(json["deletedAt"]),
    );
  }
}

class LocalSystemFacetValue {
  const LocalSystemFacetValue({
    required this.placeId,
    required this.facetKey,
    required this.value,
    required this.source,
    this.capturedAt,
  });

  final String placeId;
  final String facetKey;
  final Object? value;
  final String source;
  final DateTime? capturedAt;

  Map<String, Object?> toJson() => {
        "placeId": placeId,
        "facetKey": facetKey,
        "value": value,
        "source": source,
        "capturedAt": capturedAt?.toUtc().toIso8601String(),
      };

  factory LocalSystemFacetValue.fromJson(Map<String, dynamic> json) =>
      LocalSystemFacetValue(
        placeId: _string(json, "placeId"),
        facetKey: _string(json, "facetKey"),
        value: json["value"],
        source: _string(json, "source"),
        capturedAt: _dateTime(json["capturedAt"]),
      );
}

class LocalTrail {
  const LocalTrail({
    required this.id,
    required this.groupId,
    required this.name,
    this.notes,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
    this.version = 1,
  });

  final String id;
  final String groupId;
  final String name;
  final String? notes;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;
  final int version;

  Map<String, Object?> toJson() => {
        "id": id,
        "groupId": groupId,
        "name": name,
        "notes": notes,
        "createdAt": createdAt?.toUtc().toIso8601String(),
        "updatedAt": updatedAt?.toUtc().toIso8601String(),
        "deletedAt": deletedAt?.toUtc().toIso8601String(),
        "version": version,
      };

  factory LocalTrail.fromJson(Map<String, dynamic> json) => LocalTrail(
        id: _string(json, "id"),
        groupId: _string(json, "groupId"),
        name: _string(json, "name"),
        notes: json["notes"] as String?,
        createdAt: _dateTime(json["createdAt"]),
        updatedAt: _dateTime(json["updatedAt"]),
        deletedAt: _dateTime(json["deletedAt"]),
        version: _integer(json, "version", fallback: 1),
      );
}

class LocalTrailWaypoint {
  const LocalTrailWaypoint(
      {required this.trailId, required this.sequence, required this.placeId});

  final String trailId;
  final int sequence;
  final String placeId;

  Map<String, Object?> toJson() =>
      {"trailId": trailId, "sequence": sequence, "placeId": placeId};

  factory LocalTrailWaypoint.fromJson(Map<String, dynamic> json) =>
      LocalTrailWaypoint(
        trailId: _string(json, "trailId"),
        sequence: _integer(json, "sequence"),
        placeId: _string(json, "placeId"),
      );
}

class LocalDataBundle {
  const LocalDataBundle({
    required this.group,
    required this.exportedAt,
    this.places = const [],
    this.taxonomyNodes = const [],
    this.placeTaxonomyTags = const [],
    this.savedFilters = const [],
    this.systemFacetValues = const [],
    this.trails = const [],
    this.trailWaypoints = const [],
    this.preferences = const {},
    this.schemaVersion = currentSchemaVersion,
  });

  static const currentSchemaVersion = 1;

  final int schemaVersion;
  final DateTime exportedAt;
  final LocalGroup group;
  final List<LocalPlace> places;
  final List<LocalTaxonomyNode> taxonomyNodes;
  final List<LocalPlaceTaxonomyTag> placeTaxonomyTags;
  final List<LocalSavedFilter> savedFilters;
  final List<LocalSystemFacetValue> systemFacetValues;
  final List<LocalTrail> trails;
  final List<LocalTrailWaypoint> trailWaypoints;
  final Map<String, Object?> preferences;

  String encode() => jsonEncode(toJson());

  Map<String, Object?> toJson() => {
        "schemaVersion": schemaVersion,
        "exportedAt": exportedAt.toUtc().toIso8601String(),
        "group": group.toJson(),
        "places": _sorted(places, (item) => item.id)
            .map((item) => item.toJson())
            .toList(),
        "taxonomyNodes": _sorted(taxonomyNodes, (item) => item.id)
            .map((item) => item.toJson())
            .toList(),
        "placeTaxonomyTags": _sorted(placeTaxonomyTags,
                (item) => "${item.placeId}:${item.taxonomyNodeId}")
            .map((item) => item.toJson())
            .toList(),
        "savedFilters": _sorted(savedFilters, (item) => item.id)
            .map((item) => item.toJson())
            .toList(),
        "systemFacetValues": _sorted(
                systemFacetValues, (item) => "${item.placeId}:${item.facetKey}")
            .map((item) => item.toJson())
            .toList(),
        "trails": _sorted(trails, (item) => item.id)
            .map((item) => item.toJson())
            .toList(),
        "trailWaypoints": _sorted(
                trailWaypoints, (item) => "${item.trailId}:${item.sequence}")
            .map((item) => item.toJson())
            .toList(),
        "preferences": preferences,
      };

  factory LocalDataBundle.decode(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException("Bundle root must be a JSON object");
    }
    final version = _integer(decoded, "schemaVersion");
    if (version != currentSchemaVersion) {
      throw FormatException("Unsupported bundle schema version: $version");
    }
    final bundle = LocalDataBundle(
      schemaVersion: version,
      exportedAt: DateTime.parse(_string(decoded, "exportedAt")),
      group: LocalGroup.fromJson(_object(decoded, "group")),
      places: _objects(decoded, "places", LocalPlace.fromJson),
      taxonomyNodes:
          _objects(decoded, "taxonomyNodes", LocalTaxonomyNode.fromJson),
      placeTaxonomyTags: _objects(
          decoded, "placeTaxonomyTags", LocalPlaceTaxonomyTag.fromJson),
      savedFilters:
          _objects(decoded, "savedFilters", LocalSavedFilter.fromJson),
      systemFacetValues: _objects(
          decoded, "systemFacetValues", LocalSystemFacetValue.fromJson),
      trails: _objects(decoded, "trails", LocalTrail.fromJson),
      trailWaypoints:
          _objects(decoded, "trailWaypoints", LocalTrailWaypoint.fromJson),
      preferences: _object(decoded, "preferences"),
    );
    bundle.validate();
    return bundle;
  }

  void validate() {
    if (group.id.isEmpty || group.name.trim().isEmpty) {
      throw const FormatException("Group id and name are required");
    }
    _ensureUnique(places.map((item) => item.id), "place id");
    _ensureUnique(taxonomyNodes.map((item) => item.id), "taxonomy node id");
    _ensureUnique(trails.map((item) => item.id), "trail id");

    final placeIds = places.map((item) => item.id).toSet();
    final nodesById = {for (final node in taxonomyNodes) node.id: node};
    final trailIds = trails.map((item) => item.id).toSet();
    for (final place in places) {
      if (place.groupId != group.id || place.name.trim().isEmpty) {
        throw FormatException("Place ${place.id} has invalid group or name");
      }
      if (place.latitude < -90 ||
          place.latitude > 90 ||
          place.longitude < -180 ||
          place.longitude > 180) {
        throw FormatException(
            "Place ${place.id} has coordinates outside valid bounds");
      }
    }
    final siblingNames = <String>{};
    for (final node in taxonomyNodes) {
      if (node.groupId != group.id ||
          node.name.trim().isEmpty ||
          node.normalizedName.trim().isEmpty) {
        throw FormatException(
            "Taxonomy node ${node.id} has invalid group or name");
      }
      if (node.parentId != null && !nodesById.containsKey(node.parentId)) {
        throw FormatException(
            "Taxonomy node ${node.id} references an unknown parent");
      }
      if (node.parentId == node.id) {
        throw FormatException("Taxonomy node ${node.id} cannot parent itself");
      }
      final uniquenessKey =
          "${node.parentId ?? "<root>"}:${node.normalizedName.toLowerCase()}";
      if (!siblingNames.add(uniquenessKey)) {
        throw FormatException(
            "Taxonomy has duplicate sibling name ${node.normalizedName}");
      }
      _assertAcyclic(node, nodesById);
    }
    final tagKeys = <String>{};
    for (final tag in placeTaxonomyTags) {
      if (!placeIds.contains(tag.placeId) ||
          !nodesById.containsKey(tag.taxonomyNodeId)) {
        throw const FormatException(
            "Place taxonomy tag references a missing place or node");
      }
      if (!tagKeys.add("${tag.placeId}:${tag.taxonomyNodeId}")) {
        throw const FormatException(
            "Bundle contains duplicate place taxonomy tags");
      }
    }
    for (final filter in savedFilters) {
      if (filter.groupId != group.id || filter.name.trim().isEmpty) {
        throw FormatException(
            "Saved filter ${filter.id} has invalid group or name");
      }
      if ([...filter.includeNodeIds, ...filter.excludeNodeIds]
          .any((id) => !nodesById.containsKey(id))) {
        throw FormatException(
            "Saved filter ${filter.id} references an unknown taxonomy node");
      }
    }
    for (final facet in systemFacetValues) {
      if (!placeIds.contains(facet.placeId)) {
        throw FormatException(
            "System facet references unknown place ${facet.placeId}");
      }
    }
    final waypointKeys = <String>{};
    for (final waypoint in trailWaypoints) {
      if (!trailIds.contains(waypoint.trailId) ||
          !placeIds.contains(waypoint.placeId) ||
          waypoint.sequence <= 0) {
        throw const FormatException(
            "Trail waypoint has an invalid trail, place, or sequence");
      }
      if (!waypointKeys.add("${waypoint.trailId}:${waypoint.sequence}")) {
        throw const FormatException(
            "Trail contains duplicate waypoint sequence numbers");
      }
    }
    if (trails.any(
        (trail) => trail.groupId != group.id || trail.name.trim().isEmpty)) {
      throw const FormatException("Trail has invalid group or name");
    }
  }
}

void _assertAcyclic(
    LocalTaxonomyNode node, Map<String, LocalTaxonomyNode> nodesById) {
  final visited = <String>{node.id};
  var parentId = node.parentId;
  while (parentId != null) {
    if (!visited.add(parentId)) {
      throw FormatException("Taxonomy contains a parent cycle at ${node.id}");
    }
    parentId = nodesById[parentId]?.parentId;
  }
}

void _ensureUnique(Iterable<String> values, String label) {
  final unique = <String>{};
  for (final value in values) {
    if (!unique.add(value)) {
      throw FormatException("Bundle contains duplicate $label: $value");
    }
  }
}

List<T> _sorted<T>(List<T> values, String Function(T) keyOf) =>
    [...values]..sort((a, b) => keyOf(a).compareTo(keyOf(b)));

String _string(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) {
    throw FormatException("$key must be a non-empty string");
  }
  return value;
}

double _number(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! num || !value.isFinite) {
    throw FormatException("$key must be a finite number");
  }
  return value.toDouble();
}

int _integer(Map<String, dynamic> json, String key, {int? fallback}) {
  final value = json[key] ?? fallback;
  if (value is! int) {
    throw FormatException("$key must be an integer");
  }
  return value;
}

DateTime? _dateTime(Object? value) =>
    value == null ? null : DateTime.parse(value as String);

Map<String, dynamic> _object(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! Map<String, dynamic>) {
    throw FormatException("$key must be an object");
  }
  return value;
}

List<String> _strings(Map<String, dynamic> json, String key) {
  final value = json[key] ?? const <dynamic>[];
  if (value is! List || value.any((item) => item is! String)) {
    throw FormatException("$key must be an array of strings");
  }
  return value.cast<String>();
}

List<T> _objects<T>(Map<String, dynamic> json, String key,
    T Function(Map<String, dynamic>) decode) {
  final value = json[key] ?? const <dynamic>[];
  if (value is! List || value.any((item) => item is! Map<String, dynamic>)) {
    throw FormatException("$key must be an array of objects");
  }
  return value.cast<Map<String, dynamic>>().map(decode).toList();
}
