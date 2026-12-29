import "package:flutter/material.dart";
import "package:geolocator/geolocator.dart";
import "package:google_maps_flutter/google_maps_flutter.dart";
import "package:image_picker/image_picker.dart";

import "../components/demo_scaffold.dart";
import "../state/demo_state.dart";

Widget signInScreen(DemoState state) => DemoScaffold(
      title: "Local Profile",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          Text("Mycelia",
              style:
                  const TextStyle(fontSize: 34, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          const Text(
              "Use local mode by default. Cloud sync is optional and deferred."),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => state.toggleAuthExpired(),
            child: const Text("Continue in local mode"),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: state.toggleAuthExpired,
            child: const Text("Simulate expired cloud session"),
          ),
          const Spacer(),
          const Text("No registration required for core usage."),
        ],
      ),
    );

Widget groupSelectScreen() => DemoScaffold(
      title: "Collections",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Column(
              children: const [
                ListTile(
                    title: Text("Personal Collection"),
                    trailing: Icon(Icons.chevron_right)),
                Divider(height: 1),
                ListTile(
                    title: Text("Weekend Foragers"),
                    trailing: Icon(Icons.chevron_right)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const TextField(
              decoration: InputDecoration(
                  labelText: "Create local collection",
                  hintText: "Collection name")),
          const SizedBox(height: 12),
          FilledButton(onPressed: null, child: const Text("Create Collection")),
        ],
      ),
    );

Widget mapHomeScreen(BuildContext context, DemoState state) {
  final visiblePlaces = state.visiblePlaces;
  final initial = visiblePlaces.isNotEmpty
      ? LatLng(visiblePlaces.first.latitude, visiblePlaces.first.longitude)
      : const LatLng(45.123, -122.456);

  return Scaffold(
    appBar: AppBar(
      title: const Text("Mycelia Map"),
      actions: [
        IconButton(
          icon: const Icon(Icons.notifications_active_outlined),
          onPressed: state.toggleNotificationsEnabled,
          tooltip: "Toggle proximity notifications",
        ),
        IconButton(
          icon: const Icon(Icons.person_outline),
          onPressed: () => Navigator.pushNamed(context, "/session-expired"),
        ),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => Navigator.pushNamed(context, "/add-place"),
      icon: const Icon(Icons.add),
      label: const Text("Add"),
    ),
    body: SafeArea(
      child: Column(
        children: [
          if (state.isOffline)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.shade100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("Offline mode",
                            style: TextStyle(fontWeight: FontWeight.w600)),
                        Text(
                            "All edits are local and can be exported/imported."),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pushNamed(context, "/queued"),
                    child: const Text("Queued"),
                  )
                ],
              ),
            ),
          if (state.proximityMatches.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green.shade100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      "Nearby match: ${state.proximityMatches.length} place(s) within ${state.proximityRadiusKm.toStringAsFixed(1)} km",
                    ),
                  ),
                  TextButton(
                    onPressed: state.acknowledgeProximityAlerts,
                    child: const Text("Dismiss"),
                  )
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: TextField(
              onChanged: state.setSearchQuery,
              decoration: const InputDecoration(
                hintText:
                    "Search places or taxa (iNaturalist-style quick search)",
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                ActionChip(
                    label: const Text("Filters"),
                    onPressed: () => Navigator.pushNamed(context, "/filters")),
                const SizedBox(width: 8),
                ...state.rootTags.map(
                  (tag) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      selected: state.includeTagIds.contains(tag.id),
                      onSelected: (_) => state.toggleIncludeTag(tag.id),
                      label: Text(tag.name),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Text("Visible on map: ${visiblePlaces.length}"),
                const Spacer(),
                TextButton(
                  onPressed: state.clearFilters,
                  child: const Text("Clear"),
                )
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Expanded(
                    flex: 2,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: state.googleMapsConfigured
                          ? GoogleMap(
                              initialCameraPosition:
                                  CameraPosition(target: initial, zoom: 12),
                              markers: visiblePlaces
                                  .map(
                                    (place) => Marker(
                                      markerId: MarkerId(place.id),
                                      position: LatLng(
                                          place.latitude, place.longitude),
                                      infoWindow: InfoWindow(title: place.name),
                                    ),
                                  )
                                  .toSet(),
                            )
                          : Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.teal.shade50,
                                    Colors.green.shade100
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                              ),
                              child: Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Text("Google Maps required"),
                                    const SizedBox(height: 8),
                                    OutlinedButton(
                                      onPressed:
                                          state.toggleGoogleMapsConfigured,
                                      child:
                                          const Text("Simulate key configured"),
                                    )
                                  ],
                                ),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: Card(
                      child: ListView.builder(
                        itemCount: visiblePlaces.length,
                        itemBuilder: (context, index) {
                          final place = visiblePlaces[index];
                          return ListTile(
                            title: Text(place.name),
                            subtitle: Text(
                                "${place.distanceKm.toStringAsFixed(1)} km away"),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () =>
                                Navigator.pushNamed(context, "/place-detail"),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

Widget addPlaceScreen(BuildContext context, DemoState state) =>
    _AddPlaceScreen(state: state);

class _AddPlaceScreen extends StatefulWidget {
  const _AddPlaceScreen({required this.state});

  final DemoState state;

  @override
  State<_AddPlaceScreen> createState() => _AddPlaceScreenState();
}

class _AddPlaceScreenState extends State<_AddPlaceScreen> {
  bool _findingLocation = false;

  Future<void> _useCurrentLocation() async {
    setState(() => _findingLocation = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const LocationServiceDisabledException();
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) Navigator.pushNamed(context, "/location-denied");
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 12),
        ),
      );
      widget.state.setDraftLocation(
        latitude: position.latitude,
        longitude: position.longitude,
        sourceType: "gps",
      );
      if (mounted) Navigator.pushNamed(context, "/quick-create");
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  "Location unavailable. You can still place a pin on the map.")),
        );
      }
    } finally {
      if (mounted) setState(() => _findingLocation = false);
    }
  }

  void _openMapPicker() {
    widget.state.beginPlaceDraft(sourceType: "tap");
    Navigator.pushNamed(context, "/select-location");
  }

  Future<void> _choosePhoto(ImageSource source) async {
    final image =
        await ImagePicker().pickImage(source: source, imageQuality: 88);
    if (image == null || !mounted) return;
    final bytes = await image.readAsBytes();
    if (!mounted) return;
    widget.state.beginPlaceDraft(sourceType: "photo");
    widget.state.attachDraftPhoto(image.path, bytes: bytes);
    Navigator.pushNamed(context, "/quick-create");
  }

  Future<void> _showPhotoOptions() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text("Take a photo"),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text("Choose from library"),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (source != null) await _choosePhoto(source);
  }

  @override
  Widget build(BuildContext context) => DemoScaffold(
        title: "Add place",
        child: ListView(
          children: [
            const Text("Choose a location source",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _findingLocation ? null : _useCurrentLocation,
              icon: _findingLocation
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location),
              label: Text(_findingLocation
                  ? "Finding location..."
                  : "Use current location"),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _openMapPicker,
              icon: const Icon(Icons.add_location_alt_outlined),
              label: const Text("Choose on map"),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _showPhotoOptions,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: const Text("Add a photo"),
            ),
            const SizedBox(height: 20),
            const Text(
                "A photo can be added to any location. Automatic taxonomy recognition is planned for later."),
          ],
        ),
      );
}

Widget locationPickerScreen(BuildContext context, DemoState state) =>
    _LocationPickerScreen(state: state);

class _LocationPickerScreen extends StatefulWidget {
  const _LocationPickerScreen({required this.state});

  final DemoState state;

  @override
  State<_LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<_LocationPickerScreen> {
  GoogleMapController? _controller;
  static const LatLng _previewCenter = LatLng(45.123, -122.456);

  LatLng get _selected => widget.state.draftLatitude == null
      ? _previewCenter
      : LatLng(widget.state.draftLatitude!, widget.state.draftLongitude!);

  void _select(LatLng point) {
    widget.state.setDraftLocation(
      latitude: point.latitude,
      longitude: point.longitude,
      sourceType: widget.state.draftPhotoPath == null ? "tap" : "photo",
    );
    setState(() {});
  }

  Future<void> _useCurrentLocation() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) Navigator.pushNamed(context, "/location-denied");
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings:
            const LocationSettings(accuracy: LocationAccuracy.high),
      );
      final point = LatLng(position.latitude, position.longitude);
      _select(point);
      await _controller?.animateCamera(CameraUpdate.newLatLngZoom(point, 15));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  "Current location unavailable. Tap the map to place a pin.")),
        );
      }
    }
  }

  void _continue() {
    if (widget.state.draftLatitude == null) {
      _select(_previewCenter);
    }
    Navigator.pushNamed(context, "/quick-create");
  }

  @override
  Widget build(BuildContext context) {
    final hasSelection = widget.state.draftLatitude != null;
    return Scaffold(
      appBar: AppBar(title: const Text("Choose location")),
      body: Column(
        children: [
          Expanded(
            child: widget.state.googleMapsConfigured
                ? GoogleMap(
                    initialCameraPosition:
                        CameraPosition(target: _selected, zoom: 13),
                    onMapCreated: (controller) => _controller = controller,
                    onTap: _select,
                    markers: <Marker>{
                      if (widget.state.currentLatitude != null)
                        Marker(
                          markerId: const MarkerId("current-location"),
                          position: LatLng(widget.state.currentLatitude!,
                              widget.state.currentLongitude!),
                          icon: BitmapDescriptor.defaultMarkerWithHue(
                              BitmapDescriptor.hueAzure),
                          infoWindow:
                              const InfoWindow(title: "Current location"),
                        ),
                      if (hasSelection)
                        Marker(
                          markerId: const MarkerId("selected-location"),
                          position: _selected,
                            icon: BitmapDescriptor.defaultMarkerWithHue(
                              BitmapDescriptor.hueGreen),
                          infoWindow:
                              const InfoWindow(title: "Selected location"),
                        ),
                    },
                    myLocationButtonEnabled: false,
                    zoomControlsEnabled: false,
                  )
                : _MapPreview(onTap: _select, selection: _selected),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.place, color: Color(0xFF0D5C63)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          hasSelection
                              ? "${_selected.latitude.toStringAsFixed(5)}, ${_selected.longitude.toStringAsFixed(5)}"
                              : "Tap the map to choose a spot",
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      IconButton(
                        tooltip: "Use current location",
                        onPressed: _useCurrentLocation,
                        icon: const Icon(Icons.my_location),
                      ),
                    ],
                  ),
                  FilledButton(
                      onPressed: hasSelection ? _continue : null,
                      child: const Text("Use this location")),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MapPreview extends StatelessWidget {
  const _MapPreview({required this.onTap, required this.selection});

  final ValueChanged<LatLng> onTap;
  final LatLng selection;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final markerX =
              ((selection.longitude + 122.466) / 0.02 * constraints.maxWidth)
                  .clamp(18.0, constraints.maxWidth - 18.0);
          final markerY =
              ((45.133 - selection.latitude) / 0.02 * constraints.maxHeight)
                  .clamp(36.0, constraints.maxHeight - 36.0);
          return Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                onTapDown: (details) {
                  final x =
                      (details.localPosition.dx / constraints.maxWidth - 0.5) *
                          0.02;
                  final y =
                      (0.5 - details.localPosition.dy / constraints.maxHeight) *
                          0.02;
                  onTap(LatLng(45.123 + y, -122.456 + x));
                },
                child: CustomPaint(painter: _MapPreviewPainter()),
              ),
              Positioned(
                left: markerX - 18,
                top: markerY - 36,
                child: const Icon(Icons.add_location_alt,
                    size: 36, color: Color(0xFF0D5C63)),
              ),
              const Positioned(
                left: 16,
                top: 16,
                child: Chip(label: Text("Map preview")),
              ),
            ],
          );
        },
      );
}

class _MapPreviewPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final background = Paint()..color = const Color(0xFFE6EFE8);
    canvas.drawRect(Offset.zero & size, background);
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 12
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final minorRoad = Paint()
      ..color = const Color(0xFFD4C8A8)
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke;
    final river = Paint()
      ..color = const Color(0xFFB7D9DC)
      ..strokeWidth = 24
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(size.width * 0.08, size.height * 0.7)
      ..quadraticBezierTo(size.width * 0.45, size.height * 0.55,
          size.width * 0.92, size.height * 0.34);
    canvas.drawPath(path, river);
    canvas.drawLine(Offset(size.width * 0.08, size.height * 0.18),
        Offset(size.width * 0.9, size.height * 0.82), road);
    canvas.drawLine(Offset(size.width * 0.22, size.height * 0.92),
        Offset(size.width * 0.72, size.height * 0.1), minorRoad);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

Widget quickCreateScreen(BuildContext context, DemoState state) =>
    _QuickCreateScreen(state: state);

class _QuickCreateScreen extends StatefulWidget {
  const _QuickCreateScreen({required this.state});

  final DemoState state;

  @override
  State<_QuickCreateScreen> createState() => _QuickCreateScreenState();
}

class _QuickCreateScreenState extends State<_QuickCreateScreen> {
  late final TextEditingController _nameController =
      TextEditingController(text: widget.state.draftName);
  late final TextEditingController _descriptionController =
      TextEditingController(text: widget.state.draftDescription);

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _choosePhoto(ImageSource source) async {
    final image =
        await ImagePicker().pickImage(source: source, imageQuality: 88);
    if (image == null) return;
    widget.state.attachDraftPhoto(image.path, bytes: await image.readAsBytes());
    setState(() {});
  }

  Future<void> _showPhotoOptions() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text("Take a photo"),
                onTap: () => Navigator.pop(context, ImageSource.camera)),
            ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text("Choose from library"),
                onTap: () => Navigator.pop(context, ImageSource.gallery)),
          ],
        ),
      ),
    );
    if (source != null) await _choosePhoto(source);
  }

  void _save() {
    widget.state.setDraftName(_nameController.text);
    widget.state.setDraftDescription(_descriptionController.text);
    final place = widget.state.savePlaceDraft();
    if (place == null) return;
    Navigator.pushNamedAndRemoveUntil(context, "/map", (_) => false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text("${place.name} added")));
  }

  @override
  Widget build(BuildContext context) => DemoScaffold(
        title: "New place",
        child: ListView(
          children: [
            TextField(
              controller: _nameController,
              onChanged: (value) {
                widget.state.setDraftName(value);
                setState(() {});
              },
              decoration: const InputDecoration(labelText: "Name *"),
            ),
            const SizedBox(height: 12),
            TextField(
                controller: _descriptionController,
                onChanged: widget.state.setDraftDescription,
                maxLines: 3,
                decoration: const InputDecoration(labelText: "Description")),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: Icon(
                  widget.state.draftSourceType == "gps"
                      ? Icons.my_location
                      : Icons.place,
                  color: const Color(0xFF0D5C63),
                ),
                title: Text(widget.state.draftLatitude == null
                    ? "Location required"
                    : "${widget.state.draftLatitude!.toStringAsFixed(5)}, ${widget.state.draftLongitude!.toStringAsFixed(5)}"),
                subtitle: Text(
                    "Source: ${widget.state.draftSourceType == "gps" ? "current location" : "map pin"}"),
                trailing: IconButton(
                  tooltip: "Change location",
                  icon: const Icon(Icons.edit_location_alt_outlined),
                  onPressed: () =>
                      Navigator.pushNamed(context, "/select-location"),
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (widget.state.draftPhotoBytes != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(widget.state.draftPhotoBytes!,
                    height: 190, fit: BoxFit.cover),
              ),
              const SizedBox(height: 8),
              const ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.auto_awesome_outlined),
                title: Text("Taxonomy recognition planned"),
                subtitle: Text("You can add tags manually after saving."),
              ),
            ],
            OutlinedButton.icon(
              onPressed: _showPhotoOptions,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text(widget.state.draftPhotoBytes == null
                  ? "Add photo"
                  : "Replace photo"),
            ),
            const SizedBox(height: 16),
            FilledButton(
                onPressed: widget.state.canSavePlace &&
                        _nameController.text.trim().isNotEmpty
                    ? _save
                    : null,
                child: const Text("Save place")),
          ],
        ),
      );
}

Widget placeDetailScreen(BuildContext context) => DemoScaffold(
      title: "Chanterelle Ridge",
      child: ListView(
        children: [
          const Text("45.123, -122.456"),
          const SizedBox(height: 16),
          Row(
            children: [
              const Text("Tags",
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const Spacer(),
              TextButton(
                  onPressed: () => Navigator.pushNamed(context, "/tags"),
                  child: const Text("Manage Tags")),
            ],
          ),
          Wrap(
            spacing: 8,
            children: const [
              Chip(label: Text("species: chanterelle")),
              Chip(label: Text("terrain: mossy")),
            ],
          ),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text("Environmental context",
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  const Text("observed_date: 2026-11-02"),
                  const Text("temperature_c: --"),
                  const Text("weather_condition: --"),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                        "Some environmental facets are unavailable for this place."),
                  )
                ],
              ),
            ),
          )
        ],
      ),
    );

Widget tagsManagerScreen(BuildContext context, DemoState state) {
  if (state.taxonomyRoots.isEmpty) {
    return emptyTaxonomyScreen(context, state);
  }

  return DemoScaffold(
    title: "Taxonomy",
    child: ListView(
      children: [
        const Text("Tree taxonomy structure with reusable nested branches"),
        const SizedBox(height: 8),
        ...state.taxonomyRoots
            .map((root) => _TaxonomyTreeNode(node: root, depth: 0)),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.pushNamed(context, "/create-tag"),
          child: const Text("Create Tag"),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: state.clearTags,
          child: const Text("Reset to empty taxonomy"),
        ),
      ],
    ),
  );
}

class _TaxonomyTreeNode extends StatefulWidget {
  const _TaxonomyTreeNode({required this.node, required this.depth});

  final DemoTaxonomyNode node;
  final int depth;

  @override
  State<_TaxonomyTreeNode> createState() => _TaxonomyTreeNodeState();
}

class _TaxonomyTreeNodeState extends State<_TaxonomyTreeNode> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    final hasChildren = widget.node.children.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding:
              EdgeInsets.only(left: 12 + widget.depth * 20, right: 12),
          leading: hasChildren
              ? Icon(
                  _expanded ? Icons.expand_more : Icons.chevron_right,
                  size: 20,
                )
              : const Icon(Icons.label_important_outline, size: 18),
          title: Text(widget.node.name),
          subtitle:
              widget.node.summary != null ? Text(widget.node.summary!) : null,
          trailing: PopupMenuButton<String>(
            onSelected: (value) {
              if (value == "rename") {
                setState(() {
                  widget.node.name = "${widget.node.name} updated";
                });
              }
              if (value == "expand") {
                setState(() => _expanded = !_expanded);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: "rename", child: Text("Quick rename")),
              PopupMenuItem(value: "expand", child: Text("Toggle expand")),
            ],
          ),
          onTap:
              hasChildren ? () => setState(() => _expanded = !_expanded) : null,
        ),
        if (hasChildren && _expanded)
          ...widget.node.children.map((child) =>
              _TaxonomyTreeNode(node: child, depth: widget.depth + 1)),
      ],
    );
  }
}

Widget createTagScreen(DemoState state) => _CreateTagScreen(state: state);

class _CreateTagScreen extends StatefulWidget {
  const _CreateTagScreen({required this.state});

  final DemoState state;

  @override
  State<_CreateTagScreen> createState() => _CreateTagScreenState();
}

class _CreateTagScreenState extends State<_CreateTagScreen> {
  final TextEditingController _nameController = TextEditingController();
  String _parentId = "";

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DemoScaffold(
      title: "Create Tag",
      child: ListView(
        children: [
          TextField(
              controller: _nameController,
              decoration: const InputDecoration(labelText: "Name *")),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _parentId.isEmpty ? null : _parentId,
            decoration: const InputDecoration(labelText: "Parent (optional)"),
            items: [
              const DropdownMenuItem<String>(
                  value: "", child: Text("No parent")),
              ...widget.state.tags.map(
                (tag) => DropdownMenuItem<String>(
                  value: tag.id,
                  child: Text(tag.name),
                ),
              )
            ],
            onChanged: (value) {
              setState(() => _parentId = value ?? "");
            },
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              final parentId = _parentId.isEmpty ? null : _parentId;
              widget.state
                  .addTag(name: _nameController.text, parentId: parentId);
              Navigator.pop(context);
            },
            child: const Text("Save Tag"),
          ),
        ],
      ),
    );
  }
}

Widget filtersScreen(BuildContext context, DemoState state) => DemoScaffold(
      title: "Filters",
      child: ListView(
        children: [
          const Text("Restrict visible map items"),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: state.tags
                .map(
                  (tag) => FilterChip(
                    selected: state.includeTagIds.contains(tag.id),
                    label: Text(tag.name),
                    onSelected: (_) => state.toggleIncludeTag(tag.id),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 16),
          Text(
              "Proximity radius: ${state.proximityRadiusKm.toStringAsFixed(1)} km"),
          Slider(
            min: 0.5,
            max: 10,
            divisions: 19,
            value: state.proximityRadiusKm,
            onChanged: state.setProximityRadiusKm,
          ),
          SwitchListTile(
            value: state.notificationsEnabled,
            onChanged: (_) => state.toggleNotificationsEnabled(),
            title: const Text("Enable proximity notifications"),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text("Apply"),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: state.clearFilters,
                  child: const Text("Reset"),
                ),
              ),
            ],
          )
        ],
      ),
    );

Widget queuedChangesScreen(DemoState state) => DemoScaffold(
      title: "Queued Changes",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("Queued changes (${state.queuedChanges})",
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  const Text("• Create place: Cedar Grove"),
                  const Text("• Add tag: species/morel"),
                  const Text("• Save filter: Fall spots"),
                  const SizedBox(height: 8),
                  const Text("Last sync: 12 min ago"),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: state.isOffline ? null : state.retrySyncNow,
            child: const Text("Retry sync now"),
          ),
        ],
      ),
    );

Widget syncFailureScreen(DemoState state) => DemoScaffold(
      title: "Sync needs attention",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text("3 changes could not sync.",
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  SizedBox(height: 4),
                  Text("Nothing is lost."),
                  SizedBox(height: 8),
                  Text("Reason: Network timeout"),
                  Text("Last attempt: just now"),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
              onPressed: state.retrySyncNow, child: const Text("Retry now")),
          const SizedBox(height: 8),
          OutlinedButton(
              onPressed: state.toggleQueueFailures,
              child: const Text("Try in background")),
        ],
      ),
    );

Widget sessionExpiredScreen(DemoState state) => DemoScaffold(
      title: "Cloud session expired",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          const Text("Optional cloud session ended."),
          const Text("Local data remains available."),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: state.toggleAuthExpired,
            child: const Text("Reconnect cloud session"),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () {
              state.isOffline = true;
              state.notifyListeners();
            },
            child: const Text("Continue local-only"),
          ),
          const Spacer(),
        ],
      ),
    );

Widget emptyTaxonomyScreen(BuildContext context, DemoState state) =>
    DemoScaffold(
      title: "No tags yet",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
              "Start with starter tags, or create your own from scratch."),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: state.importStarterTags,
            child: const Text("Import all starter tags"),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => Navigator.pushNamed(context, "/create-tag"),
            child: const Text("Create first tag"),
          ),
        ],
      ),
    );

Widget locationDeniedScreen(BuildContext context) => DemoScaffold(
      title: "Location permission is off",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
              "You can still choose a location by dropping a pin on the map."),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              Navigator.pushReplacementNamed(context, "/select-location");
            },
            child: const Text("Choose on map"),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
              onPressed: Geolocator.openAppSettings,
              child: const Text("Open settings")),
        ],
      ),
    );
