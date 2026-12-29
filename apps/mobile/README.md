# Mycelia for iPhone

A map of your own places that alerts you near the ones whose tags match your rules. The design is in [docs/design](../../docs/design/v2-navigation-and-screens.md).

## Run it

You need Flutter 3.47, a Mac with an Xcode version that supports your iPhone, and an Apple ID added in Xcode for signing.

```sh
cd apps/mobile
flutter pub get
open ios/Runner.xcworkspace   # Runner > Signing & Capabilities: choose your team
flutter run --release         # with the iPhone connected
```

Use `--release` when testing alerts: a debug build cannot be opened from the home screen once it is disconnected.

## Test it

```sh
flutter test
cd ios && swiftc Runner/RegionPlanner.swift tests/planner_test.swift -o /tmp/planner && /tmp/planner
```

To save a picture of each screen:

```sh
export FLUTTER_ROOT="$(flutter --version --machine | python3 -c 'import json,sys; print(json.load(sys.stdin)["flutterRoot"])')"
SHOTS=/tmp/shots flutter test --update-goldens test/ui_test.dart
```

Alerts with the app closed can only be checked on a real iPhone: see "Device check" in [v2-proximity.md](../../docs/design/v2-proximity.md).

## Where things are

| Folder | Contents |
|---|---|
| `lib/core` | Models, tag matching, suggestions and ratings. No storage or screens |
| `lib/data` | One SQLite file per collection, import and export |
| `lib/services` | Weather and the link to Swift |
| `lib/ui` | Screens |
| `ios/Runner` | `RegionPlanner` picks which places iOS watches; `AlertEngine` watches them and posts alerts |

## What leaves the phone

- Map tiles come from OpenStreetMap, so its servers see which area is on screen. Their free servers are for light use: choose a tile provider before releasing the app.
- Weather comes from Open-Meteo. The app sends an area rounded to about 10 km and dates. Free use is non-commercial.

## Not in this version

Android, offline maps, photos in exports, and refreshing the forecast in the background.
