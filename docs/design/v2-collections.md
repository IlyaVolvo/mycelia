# Mycelia v2 Collections

A collection is the highest-level entity in Mycelia, above the tag hierarchy. One app holds any number of them, such as Mushrooms and Sightseeing. They share nothing.

## Model: mount points

| File system | Mycelia |
|---|---|
| Volume | Collection |
| Mounted | Active |
| Unmounted, data still on disk | Not active |
| Directory tree under the mount point | Categories and tags |
| Files | Places |

```
Mycelia
├─ Mushrooms      (active)
│  ├─ Species › Chanterelle › Golden chanterelle
│  ├─ Condition, Season
│  └─ places, filters, alert rules
└─ Sightseeing    (not active)
   ├─ Type › Nature › Waterfall
   ├─ Plan, Good for, Cost
   └─ places, filters, alert rules
```

A tag's full path starts with its collection: Mushrooms › Species › Chanterelle.

## Active and not active

- By default only one collection is active. Any number can be active at once, including none.
- **Active:** places are on the map, and alert rules run.
- **Not active:** hidden from the map, search and Alerts, and sends no alerts. All data is kept, and it can still be opened and edited in the Library.
- A collection you add starts as not active. The first one, created at first launch, is active.
- Active state is remembered between launches.

## Several active at once

Active collections are shown together but never merged.

| Area | Behavior |
|---|---|
| Map | All active places, told apart by the collection's color and icon |
| Search | Covers all active collections |
| Filter | Set separately for each; filtering one leaves the others as they are |
| New place, new rule | Choose one collection first; only its tags are offered. It cannot be changed after saving |
| Suggest | Ranks tags from all active collections in one list |
| Best places | One goal at a time; goals of all active collections can be chosen |
| Alerts | "Nearby now" combines them; rules are grouped by collection |
| Notifications | One per place, naming its collection |
| Groups on the map | Can contain places from several collections; shown in a dark neutral color |

## What belongs to a collection

| Separate for each collection | App-wide |
|---|---|
| Places, visits, explorations, descriptions, photos | The phone's current location |
| Categories, tag tree, best conditions | iOS location and notification permission |
| Filters, saved filters | The iOS limit of 20 monitored regions |
| Alert rules, muted places, alert history | Which collections are active |
| Recorded fields (date, weather, temperature, terrain, altitude, how much was found) | |
| Goals for Best places, and their notifications | |
| Name, icon, color | |
| Import and export files | |

There is no link between collections. To copy places, export them and import the file into the other collection.

## Adding and removing

- **Add:** Library → Add collection. Start from Mushrooms, Sightseeing or Blank, then set name, icon, color, categories and fields. Templates are copied, so later edits stay local.
- **Remove:** Library → collection → Edit → Delete. The confirmation lists what will be removed and offers an export first. The last collection cannot be deleted.
- A category that still has tags cannot be removed.

## Storage

One SQLite file and one photo folder per collection, plus a small app file.

- App file: list of collections (id, name, icon, color, order, active) and the current exploration. Swift keeps its own copy of the flat alert list.
- Collection file: everything in the first column of the table above, except name, icon and color.
- All files are opened at start, so the Library can show collections that are not active. Deleting a collection deletes its file and photo folder.
- Each collection is queried on its own and the results are combined only for display, so no query can mix them.

The schema is in `apps/mobile/lib/data/collection_store.dart`. It is separate from `db/sqlite/0001_local_schema.sql`, which the prototype uses: categories are a table instead of a fixed list, and `groups` is not used.

## Alerts

Dart evaluates each active collection separately, then writes one combined list for Swift, with the collection id on each entry. The 19 nearest places are chosen across all active collections. Activating or deactivating a collection rewrites the list immediately.
