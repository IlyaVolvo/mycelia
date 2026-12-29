import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'app_state.dart';
import 'core/models.dart';
import 'services/native.dart';
import 'services/weather.dart';
import 'ui/alerts.dart';
import 'ui/common.dart';
import 'ui/library.dart';
import 'ui/map_tab.dart';
import 'ui/suggest.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final root = Directory(path.join((await getApplicationSupportDirectory()).path, 'mycelia'))..createSync(recursive: true);
  runApp(MyceliaApp(AppState(root: root, native: Native(), weather: OpenMeteo())));
}

class MyceliaApp extends StatelessWidget {
  const MyceliaApp(this.state, {super.key});
  final AppState state;
  @override
  Widget build(BuildContext context) => AppScope(state: state, child: MaterialApp(title: 'Mycelia', debugShowCheckedModeBanner: false, theme: appTheme(), home: const Home()));
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  final _focus = MapFocus();
  final _day = DayChoice();
  int _tab = 0;
  bool _started = false, _welcomed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => AppScope.read(context).start(_open));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focus.dispose();
    _day.dispose();
    super.dispose();
  }

  /// Permissions can change in Settings, and the signal can come back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final app = AppScope.read(context);
    app.refreshAccess();
    app.refreshForecast();
    app.retryWaiting();
  }

  /// A tapped notification: "collection|place", or "day|collection|goal|date".
  void _open(String id) {
    if (!mounted) return;
    final app = AppScope.read(context), p = id.split('|');
    Navigator.of(context).popUntil((r) => r.isFirst);
    if (p.first == 'day' && p.length == 4) {
      setState(() => _tab = 1);
      _day.set(() => _day
        ..places = true
        ..own = null
        ..goal = (p[1], p[2])
        ..date = DateTime.tryParse(p[3]));
    } else if (p.length == 2 && app.collection(p[0])?.place(p[1]) != null) {
      setState(() => _tab = 0);
      _focus.showPlace(app.collection(p[0])!, p[1]);
    }
  }

  void _showOnMap(Collection c, Set<String> tags) {
    final app = AppScope.read(context);
    for (final x in app.collections) {
      x.filter = PlaceFilter();
    }
    c.filter = PlaceFilter(tags: {...tags});
    Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() => _tab = 0);
    app.touch();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.showFiltered());
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (app.collections.isEmpty) return _welcomed || app.access != LocationAccess.notAsked ? const CollectionForm(first: true) : _welcome(app);
    return Scaffold(
        resizeToAvoidBottomInset: false,
        body: IndexedStack(index: _tab, children: [
          MapTab(_focus, openAlerts: () => setState(() => _tab = 2)),
          SafeArea(bottom: false, child: SuggestTab(_day, showOnMap: _showOnMap)),
          const SafeArea(bottom: false, child: AlertsTab()),
          const SafeArea(bottom: false, child: LibraryTab()),
        ]),
        bottomNavigationBar: NavigationBar(
            backgroundColor: Colors.white, indicatorColor: const Color(0xFFDFECEB), selectedIndex: _tab, onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.map_outlined), selectedIcon: Icon(Icons.map), label: 'Map'),
              NavigationDestination(icon: Icon(Icons.wb_cloudy_outlined), selectedIcon: Icon(Icons.wb_cloudy), label: 'Suggest'),
              NavigationDestination(icon: Icon(Icons.notifications_outlined), selectedIcon: Icon(Icons.notifications), label: 'Alerts'),
              NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: 'Library'),
            ]));
  }

  Widget _welcome(AppState app) => Scaffold(
      backgroundColor: teal,
      body: SafeArea(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Spacer(),
                const Icon(Icons.forest, size: 84, color: orange),
                const SizedBox(height: 28),
                const Text('Remember the places that matter', style: TextStyle(fontSize: 34, height: 1.1, fontWeight: FontWeight.w700, color: Colors.white)),
                const SizedBox(height: 14),
                const Text('Save spots, tag them your way, and hear about it when you come near one. Your places stay on this phone.', style: TextStyle(fontSize: 17, height: 1.45, color: Colors.white)),
                const Spacer(),
                const Text('Location shows where you are on the map and how far each place is.', style: TextStyle(color: Color(0xFFCFE4E2))),
                const SizedBox(height: 16),
                FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: orange, foregroundColor: ink),
                    onPressed: () async {
                      await app.native.requestWhileUsing();
                      await app.refreshAccess();
                      if (mounted) setState(() => _welcomed = true);
                    },
                    child: const Text('Continue')),
                const SizedBox(height: 8),
                TextButton(style: TextButton.styleFrom(foregroundColor: Colors.white), onPressed: () => setState(() => _welcomed = true), child: const Text('Not now')),
              ]))));
}
