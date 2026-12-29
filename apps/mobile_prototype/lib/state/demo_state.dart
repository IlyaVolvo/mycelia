import "dart:convert";

import "package:flutter/foundation.dart";

import "../data/local_data_store.dart";

class DemoTag {
  DemoTag({
    required this.id,
    required this.name,
    this.parentId,
  });

  final String id;
  String name;
  String? parentId;
}

class DemoTaxonomyNode {
  DemoTaxonomyNode({
    required this.id,
    required this.name,
    this.summary,
    List<DemoTaxonomyNode>? children,
  }) : children = children ?? <DemoTaxonomyNode>[];

  final String id;
  String name;
  String? summary;
  final List<DemoTaxonomyNode> children;
}

class DemoPlace {
  DemoPlace({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.tagIds,
    required this.distanceKm,
    this.sourceType = "tap",
    this.photoPath,
    this.description = "",
    this.photoBytes,
  });

  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final Set<String> tagIds;
  final double distanceKm;
  final String sourceType;
  final String? photoPath;
  final String description;
  final Uint8List? photoBytes;
}

class DemoState extends ChangeNotifier {
  static const _snapshotKey = "demo-state-v1";

  LocalDataStore? _store;
  Future<void> _pendingWrite = Future<void>.value();

  bool isOffline = true;
  bool authExpired = false;
  bool queueHasFailures = true;
  bool googleMapsConfigured = false;
  bool notificationsEnabled = true;
  bool allTrailsIntegrationEnabled = false;
  String searchQuery = "";
  double proximityRadiusKm = 1.5;
  int queuedChanges = 7;
  String draftName = "";
  String draftDescription = "";
  double? draftLatitude;
  double? draftLongitude;
  double? currentLatitude;
  double? currentLongitude;
  String draftSourceType = "tap";
  String? draftPhotoPath;
  Uint8List? draftPhotoBytes;

  final Set<String> includeTagIds = <String>{};
  final Set<String> _acknowledgedNotificationPlaceIds = <String>{};

  final List<DemoTag> tags = <DemoTag>[
    DemoTag(id: "species", name: "Species"),
    DemoTag(
        id: "species-chanterelle", name: "Chanterelle", parentId: "species"),
    DemoTag(id: "species-morel", name: "Morel", parentId: "species"),
    DemoTag(id: "terrain", name: "Terrain"),
    DemoTag(id: "terrain-mossy", name: "Mossy", parentId: "terrain"),
    DemoTag(id: "season", name: "Season"),
    DemoTag(id: "season-fall", name: "Fall", parentId: "season"),
  ];

  final List<DemoTaxonomyNode> taxonomyRoots = <DemoTaxonomyNode>[
    DemoTaxonomyNode(
      id: "mushrooms",
      name: "Mushrooms",
      summary: "Simple root taxonomy for field identification.",
      children: <DemoTaxonomyNode>[
        DemoTaxonomyNode(
          id: "boletes",
          name: "Boletes",
          summary: "Caps and pores instead of gills.",
          children: <DemoTaxonomyNode>[
            DemoTaxonomyNode(
              id: "bay-bolete",
              name: "Bay Bolete",
              summary: "A rich woodland find with a brown cap and stout stem.",
            ),
            DemoTaxonomyNode(
              id: "king-bolete",
              name: "King Bolete",
              summary: "Large, pale-brown cap with a thick white stem.",
            ),
          ],
        ),
        DemoTaxonomyNode(
          id: "chanterelles",
          name: "Chanterelles",
          summary:
              "Golden, shallow-frilled mushrooms often found in mossy woods.",
          children: <DemoTaxonomyNode>[
            DemoTaxonomyNode(
              id: "golden-chanterelle",
              name: "Golden Chanterelle",
              summary: "Bright yellow, ridge-like gills and a fruity aroma.",
            ),
          ],
        ),
        DemoTaxonomyNode(
          id: "slippery-jack",
          name: "Slippery Jack",
          summary:
              "Sticky cap species often found near conifers and open ground.",
          children: <DemoTaxonomyNode>[
            DemoTaxonomyNode(
              id: "common-slippery-jack",
              name: "Common Slippery Jack",
              summary: "Brown, slimy cap and an oily feel when fresh.",
            ),
          ],
        ),
      ],
    ),
  ];

  final List<DemoPlace> places = <DemoPlace>[
    DemoPlace(
      id: "place-1",
      name: "Chanterelle Ridge",
      latitude: 45.123,
      longitude: -122.456,
      tagIds: <String>{"species-chanterelle", "terrain-mossy", "season-fall"},
      distanceKm: 0.7,
    ),
    DemoPlace(
      id: "place-2",
      name: "Cedar Grove",
      latitude: 45.130,
      longitude: -122.470,
      tagIds: <String>{"species-morel", "terrain-mossy"},
      distanceKm: 2.4,
    ),
    DemoPlace(
      id: "place-3",
      name: "Hemlock Bench",
      latitude: 45.118,
      longitude: -122.443,
      tagIds: <String>{"species-chanterelle", "season-fall"},
      distanceKm: 1.1,
    ),
  ];

  bool get hasAnyTags => tags.isNotEmpty;

  Future<void> hydrate(LocalDataStore store) async {
    _store = store;
    final encoded = await store.loadSnapshot(_snapshotKey);
    if (encoded == null) {
      return;
    }

    final decoded = jsonDecode(encoded);
    if (decoded is! Map<String, dynamic> || decoded["schemaVersion"] != 1) {
      return;
    }

    final restoredTags = _decodeList(decoded["tags"], _tagFromJson);
    final restoredRoots =
        _decodeList(decoded["taxonomyRoots"], _taxonomyNodeFromJson);
    final restoredPlaces = _decodeList(decoded["places"], _placeFromJson);

    tags
      ..clear()
      ..addAll(restoredTags);
    taxonomyRoots
      ..clear()
      ..addAll(restoredRoots);
    places
      ..clear()
      ..addAll(restoredPlaces);
    includeTagIds
      ..clear()
      ..addAll(_decodeStrings(decoded["includeTagIds"]));
    _acknowledgedNotificationPlaceIds
      ..clear()
      ..addAll(_decodeStrings(decoded["acknowledgedNotificationPlaceIds"]));
    isOffline = decoded["isOffline"] as bool? ?? isOffline;
    authExpired = decoded["authExpired"] as bool? ?? authExpired;
    queueHasFailures = decoded["queueHasFailures"] as bool? ?? queueHasFailures;
    googleMapsConfigured =
        decoded["googleMapsConfigured"] as bool? ?? googleMapsConfigured;
    notificationsEnabled =
        decoded["notificationsEnabled"] as bool? ?? notificationsEnabled;
    allTrailsIntegrationEnabled =
        decoded["allTrailsIntegrationEnabled"] as bool? ??
            allTrailsIntegrationEnabled;
    searchQuery = decoded["searchQuery"] as String? ?? searchQuery;
    proximityRadiusKm =
        (decoded["proximityRadiusKm"] as num?)?.toDouble() ?? proximityRadiusKm;
    queuedChanges = decoded["queuedChanges"] as int? ?? queuedChanges;
    notifyListeners();
  }

  Future<void> flushPersistence() => _pendingWrite;

  bool get canSavePlace =>
      draftName.trim().isNotEmpty &&
      draftLatitude != null &&
      draftLongitude != null;

  List<DemoTag> get rootTags =>
      tags.where((tag) => tag.parentId == null).toList();

  List<DemoTag> get visibleTags {
    final query = searchQuery.trim().toLowerCase();
    if (query.isEmpty) {
      return tags;
    }
    return tags.where((tag) => tag.name.toLowerCase().contains(query)).toList();
  }

  List<DemoPlace> get visiblePlaces {
    final query = searchQuery.trim().toLowerCase();
    final expandedFilters = _expandedIncludeTagIds();

    return places.where((place) {
      if (query.isNotEmpty && !place.name.toLowerCase().contains(query)) {
        return false;
      }
      if (expandedFilters.isEmpty) {
        return true;
      }
      return place.tagIds.any(expandedFilters.contains);
    }).toList();
  }

  List<DemoPlace> get proximityMatches {
    if (!notificationsEnabled) {
      return const <DemoPlace>[];
    }

    return visiblePlaces
        .where((place) => place.distanceKm <= proximityRadiusKm)
        .where((place) => !_acknowledgedNotificationPlaceIds.contains(place.id))
        .toList();
  }

  void toggleOffline() {
    isOffline = !isOffline;
    _notifyChanged();
  }

  void toggleAuthExpired() {
    authExpired = !authExpired;
    _notifyChanged();
  }

  void toggleQueueFailures() {
    queueHasFailures = !queueHasFailures;
    _notifyChanged();
  }

  void toggleGoogleMapsConfigured() {
    googleMapsConfigured = !googleMapsConfigured;
    _notifyChanged();
  }

  void toggleAllTrailsIntegration() {
    allTrailsIntegrationEnabled = !allTrailsIntegrationEnabled;
    _notifyChanged();
  }

  void toggleNotificationsEnabled() {
    notificationsEnabled = !notificationsEnabled;
    _notifyChanged();
  }

  void beginPlaceDraft({String sourceType = "tap"}) {
    draftName = "";
    draftDescription = "";
    draftLatitude = null;
    draftLongitude = null;
    draftSourceType = sourceType;
    draftPhotoPath = null;
    draftPhotoBytes = null;
    _notifyChanged();
  }

  void setDraftLocation({
    required double latitude,
    required double longitude,
    required String sourceType,
  }) {
    draftLatitude = latitude;
    draftLongitude = longitude;
    draftSourceType = sourceType;
    if (sourceType == "gps") {
      currentLatitude = latitude;
      currentLongitude = longitude;
    }
    _notifyChanged();
  }

  void setDraftName(String value) {
    draftName = value;
    _notifyChanged();
  }

  void setDraftDescription(String value) {
    draftDescription = value;
    _notifyChanged();
  }

  void attachDraftPhoto(String? path, {Uint8List? bytes}) {
    draftPhotoPath = path;
    draftPhotoBytes = bytes;
    if (path != null && draftSourceType == "tap") {
      draftSourceType = "photo";
    }
    _notifyChanged();
  }

  DemoPlace? savePlaceDraft() {
    if (!canSavePlace) {
      return null;
    }

    final place = DemoPlace(
      id: "place-${DateTime.now().microsecondsSinceEpoch}",
      name: draftName.trim(),
      latitude: draftLatitude!,
      longitude: draftLongitude!,
      tagIds: <String>{},
      distanceKm: 0,
      sourceType: draftSourceType,
      photoPath: draftPhotoPath,
      description: draftDescription.trim(),
      photoBytes: draftPhotoBytes,
    );
    places.insert(0, place);
    _notifyChanged();
    return place;
  }

  void setSearchQuery(String value) {
    searchQuery = value;
    _notifyChanged();
  }

  void setProximityRadiusKm(double value) {
    proximityRadiusKm = value;
    _notifyChanged();
  }

  void toggleIncludeTag(String tagId) {
    if (includeTagIds.contains(tagId)) {
      includeTagIds.remove(tagId);
    } else {
      includeTagIds.add(tagId);
    }
    _notifyChanged();
  }

  void clearFilters() {
    includeTagIds.clear();
    searchQuery = "";
    _notifyChanged();
  }

  void acknowledgeProximityAlerts() {
    for (final place in proximityMatches) {
      _acknowledgedNotificationPlaceIds.add(place.id);
    }
    _notifyChanged();
  }

  void addTag({required String name, String? parentId}) {
    final normalized = name.trim();
    if (normalized.isEmpty) {
      return;
    }

    final idBase =
        normalized.toLowerCase().replaceAll(RegExp(r"[^a-z0-9]+"), "-");
    final id = "tag-$idBase-${tags.length + 1}";
    tags.add(DemoTag(id: id, name: normalized, parentId: parentId));
    _notifyChanged();
  }

  void renameTag(String tagId, String newName) {
    final tag = _findTagById(tagId);
    if (tag == null) {
      return;
    }

    final cleaned = newName.trim();
    if (cleaned.isEmpty) {
      return;
    }

    tag.name = cleaned;
    _notifyChanged();
  }

  void moveTag(String tagId, String? newParentId) {
    final tag = _findTagById(tagId);
    if (tag == null || newParentId == tag.id) {
      return;
    }

    if (newParentId != null && _isDescendant(newParentId, tag.id)) {
      return;
    }

    tag.parentId = newParentId;
    _notifyChanged();
  }

  void importStarterTags() {
    if (tags.isEmpty) {
      tags.addAll(<DemoTag>[
        DemoTag(id: "species", name: "Species"),
        DemoTag(id: "terrain", name: "Terrain"),
        DemoTag(id: "season", name: "Season"),
      ]);
    }
    _notifyChanged();
  }

  void clearTags() {
    tags.clear();
    taxonomyRoots.clear();
    includeTagIds.clear();
    _notifyChanged();
  }

  void retrySyncNow() {
    queueHasFailures = false;
    isOffline = false;
    queuedChanges = 0;
    _notifyChanged();
  }

  bool _isDescendant(String possibleDescendantId, String ancestorId) {
    var currentId = possibleDescendantId;
    while (true) {
      final current = _findTagById(currentId);
      if (current == null || current.parentId == null) {
        return false;
      }
      if (current.parentId == ancestorId) {
        return true;
      }
      currentId = current.parentId!;
    }
  }

  DemoTag? _findTagById(String id) {
    for (final tag in tags) {
      if (tag.id == id) {
        return tag;
      }
    }
    return null;
  }

  Set<String> _expandedIncludeTagIds() {
    if (includeTagIds.isEmpty) {
      return const <String>{};
    }

    final expanded = <String>{...includeTagIds};
    final queue = <String>[...includeTagIds];
    while (queue.isNotEmpty) {
      final current = queue.removeLast();
      final children =
          tags.where((tag) => tag.parentId == current).map((tag) => tag.id);
      for (final childId in children) {
        if (expanded.add(childId)) {
          queue.add(childId);
        }
      }
    }
    return expanded;
  }

  void _notifyChanged() {
    notifyListeners();
    final store = _store;
    if (store == null) {
      return;
    }
    final encoded = jsonEncode(_toJson());
    _pendingWrite = _pendingWrite
        .then((_) => store.saveSnapshot(_snapshotKey, encoded))
        .catchError((Object _) {});
  }

  Map<String, Object?> _toJson() => {
        "schemaVersion": 1,
        "isOffline": isOffline,
        "authExpired": authExpired,
        "queueHasFailures": queueHasFailures,
        "googleMapsConfigured": googleMapsConfigured,
        "notificationsEnabled": notificationsEnabled,
        "allTrailsIntegrationEnabled": allTrailsIntegrationEnabled,
        "searchQuery": searchQuery,
        "proximityRadiusKm": proximityRadiusKm,
        "queuedChanges": queuedChanges,
        "includeTagIds": includeTagIds.toList()..sort(),
        "acknowledgedNotificationPlaceIds":
            _acknowledgedNotificationPlaceIds.toList()..sort(),
        "tags": tags
            .map((tag) =>
                {"id": tag.id, "name": tag.name, "parentId": tag.parentId})
            .toList(),
        "taxonomyRoots": taxonomyRoots.map(_taxonomyNodeToJson).toList(),
        "places": places
            .map((place) => {
                  "id": place.id,
                  "name": place.name,
                  "latitude": place.latitude,
                  "longitude": place.longitude,
                  "tagIds": place.tagIds.toList()..sort(),
                  "distanceKm": place.distanceKm,
                })
            .toList(),
      };

  static List<T> _decodeList<T>(
      Object? value, T Function(Map<String, dynamic>) decode) {
    if (value is! List) {
      return <T>[];
    }
    return value.whereType<Map<String, dynamic>>().map(decode).toList();
  }

  static List<String> _decodeStrings(Object? value) =>
      value is List ? value.whereType<String>().toList() : <String>[];

  static DemoTag _tagFromJson(Map<String, dynamic> json) => DemoTag(
        id: json["id"] as String,
        name: json["name"] as String,
        parentId: json["parentId"] as String?,
      );

  static DemoTaxonomyNode _taxonomyNodeFromJson(Map<String, dynamic> json) =>
      DemoTaxonomyNode(
        id: json["id"] as String,
        name: json["name"] as String,
        summary: json["summary"] as String?,
        children: _decodeList(json["children"], _taxonomyNodeFromJson),
      );

  static DemoPlace _placeFromJson(Map<String, dynamic> json) => DemoPlace(
        id: json["id"] as String,
        name: json["name"] as String,
        latitude: (json["latitude"] as num).toDouble(),
        longitude: (json["longitude"] as num).toDouble(),
        tagIds: _decodeStrings(json["tagIds"]).toSet(),
        distanceKm: (json["distanceKm"] as num).toDouble(),
      );

  static Map<String, Object?> _taxonomyNodeToJson(DemoTaxonomyNode node) => {
        "id": node.id,
        "name": node.name,
        "summary": node.summary,
        "children": node.children.map(_taxonomyNodeToJson).toList(),
      };
}
