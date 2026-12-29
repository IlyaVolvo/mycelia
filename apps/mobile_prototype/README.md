# Mycelia Clickable Flutter Prototype

This is a clickable prototype of the local-first v1 flow and edge-case interactions.

## Included

- Primary screens: local profile, collection select, Google Maps-backed map home, add place, quick create, place detail, tags manager, create tag, filters.
- Edge-case screens: offline queue, sync failure recovery, session expiry, empty taxonomy onboarding, location permission denied fallback.
- Global toggles on the home screen to simulate app conditions.
- Live filtering that restricts visible map places and list items.
- Proximity alert simulation for places matching active selection criteria.

## Run

1. Install Flutter SDK (stable channel).
2. From this directory, run:

```bash
flutter pub get
flutter run
```

## Notes

- This prototype uses local in-memory state only and does not require backend APIs.
- Route map is defined in lib/main.dart.
- Screen implementations are in lib/screens/flow_screens.dart.
- Google Maps SDK keys are required on device builds to render the embedded map surface.
