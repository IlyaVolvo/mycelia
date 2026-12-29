# Mycelia v2 Navigation and Screens

Clickable mocks: `mocks/v2-screens.html` (open in a browser). Alert behavior: `v2-proximity.md`. Independent collections: `v2-collections.md`. What, when and where to go: `v2-suggest.md`. Visits and exploration: `v2-visits.md`.

## Scope

- Flutter app, iPhone first, Android later.
- Your own places, stored on the phone, with GeoJSON and CSV import and export.
- Independent collections are the top level, such as Mushrooms and Sightseeing. One is active by default; more can be activated.
- No account, groups or sync in this version. Sign-in, group selection, queue, sync failure and session screens are removed.

## What a place contains

| Part | Required | Purpose |
|---|---|---|
| Name, location | Yes | |
| Tags | At least one | Your own classification; drives filters and alerts |
| Visits | Zero or more | Each has a date, how much was found, conditions (weather, temperature, recent rain) that fill in by themselves, and optional text. See `v2-visits.md` |
| Details | No | System fields of the spot itself: terrain, altitude, GPS accuracy |
| Description | No | Free text, for anything that does not fit a tag or a field |
| Photo | No | |

## Navigation

Four tabs: **Map**, **Suggest**, **Alerts**, **Library**. Map, Suggest and Alerts combine the active collections. The Library lists all collections, and everything else sits inside one. Filtering and adding open as sheets over the map.

| Flow | Path |
|---|---|
| First launch | Welcome → Location request → New collection → Starter tags → Map |
| Activate a collection | Map or Alerts → Active collections → turn on |
| Add a collection | Library → New collection → Starter tags → its page |
| Remove a collection | Library → Collection → Edit → Delete |
| Find a place | Map → Filter → Place preview → Place detail |
| Add a place | Map → Add → Current location, pin or photo → New place → Map with the new place selected |
| Log a visit | Map → Place preview → Log visit |
| Explore live | Map → Explore → log visits → Finish |
| Add a past exploration | Map → Explore → Past exploration |
| Complete visits later | Library → Collection → Visits to complete |
| Decide what, when and where | Suggest → choose a day → Suggestion → Map, filtered to those places |
| Find the best places | Suggest → Best places → goal → Why this place → Directions or Place detail |
| Decide what counts | Best places → Edit goal or New goal |
| Hear about a good day | Notification → Best places for that day |
| Set best conditions | Library → Collection → Tags → tag → Best conditions |
| Create an alert | Alerts → Rule editor → "Always" location request (first rule only) → Alerts |
| Create an alert from a filter | Map → Filter → Rule editor, with tags filled in |
| Get an alert | Notification → Map with the place selected → Place detail |
| Build a tag tree | Library → Collection → Tags → + on a row, or New → New tag → Choose the parent |
| Import | Library → Collection → Import review → Collection |
| Permissions | Library → Settings |

## Screens

| Screen | Main content | Rules |
|---|---|---|
| Welcome | Purpose, data stays on the phone | |
| Location request | Reason for access | Shown before the iOS prompt; "Not now" continues |
| Active collections | A switch for each collection | Opens from Map and Alerts |
| New / edit collection | Template, name, icon, color, categories, fields | See `v2-collections.md` |
| Starter tags | Switch per category | All, some or none |
| Map home | Search, filter chips, pins, groups, nearby card | See "Map pins" |
| Filter | Tag tree, date, weather, temperature, terrain, live count | Can be saved, or turned into an alert rule; the rule uses the tags only |
| Place preview | Distance, last visit, first two lines of the description, tags, log a visit | Map stays visible |
| Place detail | Photo or map, directions, description, full tag paths, visits, details, photos from visits, matching rules, mute | Tags and details are editable here |
| Add a place | Current location, pin, photo | Current location is disabled when location is off |
| Place the pin | Map, distance from you | Tap to move the pin |
| New / edit place | Name, label, tags, first visit (new places only), details, description, location, photo | Name, location and at least one tag are required |
| Details | Date, time, weather, temperature, terrain, altitude, GPS accuracy | See "Details" |
| Choose tags | Tag tree, "New tag" | Shared by places and rules; a new tag is selected on return |
| Suggest, Suggestion, Conditions, Best conditions | See `v2-suggest.md` | |
| Best places, Why this place, Goal, Good day notification | See `v2-best-places.md` | Second view of the Suggest tab |
| Alerts | Nearby now, rules with switches | Explains any missing permission at the top |
| Rule editor | Name, tags, distance, map, match count | At least one tag; name defaults to the tag names |
| "Always" request | Reason, and what works without it | Shown once, after the first rule is saved |
| Library | All collections, active first; add a collection | |
| Collection | Active switch, tags, import, export, places | Sort by distance or name |
| Tags | Expandable tree with place counts | + adds a tag under that row |
| New / edit tag | Name, parent, preview of the position | See "Tag tree" |
| Import review | New, already saved, with a problem | Nothing is saved until confirmed; default for duplicates is to keep yours |
| Settings | Location and notifications for the whole app | |

## Tag tree

- Each collection defines its own categories at the top (for Mushrooms: species, condition, season), with any number of levels below. The add and edit controls are the same at every level; this replaces the v1 rule that hid deeper levels behind an advanced mode.
- A place can be tagged at any level, such as Chanterelle or Pacific golden.
- In filters and rules, selecting a tag includes everything under it. Those rows show as "included".
- Changing a tag's parent moves everything under it too. A tag cannot be moved under itself.
- Deleting a tag moves its children up one level and removes the tag from places, filters and rules.
- If this leaves a place with no tags, the place is kept and shows "No tags yet". It cannot match a rule until it is tagged.
- Names must be unique among tags with the same parent.

## Details

The standard system fields. Date, time, weather and temperature belong to a visit; terrain, altitude and GPS accuracy belong to the place. Each collection chooses which ones it records; Sightseeing starts with date only. All are optional and never block saving.

| Field | Filled in by | Editable |
|---|---|---|
| Date, time | Phone clock, or the photo | Yes |
| Weather | Weather service or you: sunny, cloudy, rain, snow, fog, windy | Yes |
| Rain in the 3 days before | Weather service or you: none, some, a lot | Yes |
| Temperature (°C), humidity, visibility, wind | Weather service or you | Yes |
| Terrain | You: conifer forest, hardwood forest, mixed forest, meadow, wetland, rocky, burn area | Yes |
| Altitude, GPS accuracy | Phone, when using the current location; altitude also from a photo | No |

- Missing values show as "Not recorded".
- Filters: date, weather, temperature and terrain. Places with no value are left out when that filter is on.
- This replaces the v1 rule that these fields are read-only. Weather, temperature and recent rain are filled in from a weather service, and the user can correct them.
- Terrain, altitude and GPS accuracy use the existing `system_facet_definitions` and `place_system_facet_values` tables, with a new editable `terrain` definition. Date, time, weather and temperature are stored on visits (see `v2-visits.md`). `unknown` weather is stored as no value.

- Terrain was a tag category in v1. It is now a system field, so it has a fixed list instead of a tree, and alert rules cannot use it. Suggest uses it to order places.

## Description

- Free text with line breaks, no length limit shown to the user.
- Included in search, together with the name and tags.
- Not used by filters or alert rules.
- Exported and imported with the place. Stored in the existing `places.description` column.

## Map pins

- **Color and icon:** the collection the place belongs to.
- **Orange dot and ring:** an enabled rule matches. The ring is the alert distance.
- **Gray:** muted.
- **Label:** point to a pin, or touch and hold it on the phone, to see its label without opening the place. The label is optional, up to 60 characters; without one the name is shown. A group shows its first three.
- **Number:** several places close together. Tap to zoom in. Dark if they belong to different collections.

## Problem states

| State | What the user sees |
|---|---|
| Location off | Map and pins still work; no distances or alerts; link to Settings |
| Location "While Using" only | Alerts tab says alerts work only while the app is open |
| Notifications off | Matches still show in the app; link to Settings |
| No forecast | Enter conditions by hand |
| No active collections | Choose collections |
| Import row without a tag | Choose a tag for these rows before importing (not in the mocks) |
| No places | Add a place, or import a file |
| No matches | Clear filter |
| Photo has no location | Go to "Place the pin" (not in the mocks) |

## Not in this version

Trails, route tracking, accounts, sharing, offline maps.
