import "package:flutter/material.dart";
import "package:google_fonts/google_fonts.dart";

import "components/demo_scaffold.dart";
import "data/local_data_store.dart";
import "screens/flow_screens.dart";
import "screens/home_screen.dart";
import "state/demo_state.dart";

void main() {
  runApp(const MyceliaPrototypeApp());
}

class MyceliaPrototypeApp extends StatefulWidget {
  const MyceliaPrototypeApp({super.key});

  @override
  State<MyceliaPrototypeApp> createState() => _MyceliaPrototypeAppState();
}

class _MyceliaPrototypeAppState extends State<MyceliaPrototypeApp> {
  final DemoState _state = DemoState();

  @override
  void initState() {
    super.initState();
    _state.addListener(_stateListener);
    _initializeStorage();
  }

  @override
  void dispose() {
    _state.removeListener(_stateListener);
    _state.dispose();
    super.dispose();
  }

  void _stateListener() => setState(() {});

  Future<void> _initializeStorage() async {
    final store = await LocalDataStore.open();
    try {
      await _state.hydrate(store);
    } on Object {
      await _state.hydrate(await LocalDataStore.openMemory());
    }
  }

  @override
  Widget build(BuildContext context) {
    final base = ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF0D5C63),
        primary: const Color(0xFF0D5C63),
        secondary: const Color(0xFFF4A259),
      ),
      useMaterial3: true,
    );

    return MaterialApp(
      title: "Mycelia Clickable Prototype",
      theme: base.copyWith(
        textTheme: GoogleFonts.spaceGroteskTextTheme(base.textTheme),
      ),
      initialRoute: "/map",
      routes: {
        "/": (context) => tagsManagerScreen(context, _state),
        "/taxonomy": (context) => tagsManagerScreen(context, _state),
        "/prototype": (context) => DemoScaffold(
              title: "Prototype Navigator",
              child: HomeScreen(state: _state),
            ),
        "/sign-in": (context) => signInScreen(_state),
        "/group": (context) => groupSelectScreen(),
        "/map": (context) => mapHomeScreen(context, _state),
        "/add-place": (context) => addPlaceScreen(context, _state),
        "/select-location": (context) => locationPickerScreen(context, _state),
        "/quick-create": (context) => quickCreateScreen(context, _state),
        "/place-detail": (context) => placeDetailScreen(context),
        "/tags": (context) => tagsManagerScreen(context, _state),
        "/create-tag": (context) => createTagScreen(_state),
        "/filters": (context) => filtersScreen(context, _state),
        "/queued": (context) => queuedChangesScreen(_state),
        "/sync-failure": (context) => syncFailureScreen(_state),
        "/session-expired": (context) => sessionExpiredScreen(_state),
        "/empty-taxonomy": (context) => emptyTaxonomyScreen(context, _state),
        "/location-denied": (context) => locationDeniedScreen(context),
      },
    );
  }
}
