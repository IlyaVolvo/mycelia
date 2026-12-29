# Mycelia v2 Visits and Exploration

A **place** is a fixed spot. A **visit** is one time you were there and what you found. A place has zero or more visits.

## What is stored where

| Place (does not change) | Visit (one per time) |
|---|---|
| Name, location | Date and time |
| Tags | How much was found, for each tag: none, few, a lot |
| Terrain, altitude, GPS accuracy | Conditions: weather, temperature, rain in the 3 days before, humidity, visibility, wind |
| Description of the spot | Description of that visit |
| Photo, label | Photos |

- **Date and location are assumed.** A visit logged on the spot takes the current date and time, and the place's location.
- **Conditions fill in by themselves** when the date is exact. See "Conditions".
- **Everything else is optional.** A visit can be only a date.
- **Amounts stay qualitative:** none, few, a lot. There are no counts or weights.
- **"None" is a real result.** It is different from not recording an amount, and Suggest learns from it.
- **Rough dates are allowed:** exact day, month, or year only. "Three years ago" is saved as 2023, not as an invented day.
- Finding something that the place is not tagged with adds that tag to the place, so its alerts also change.

Amounts are recorded for tags in the collection's first category (Species in Mushrooms). A collection can turn this off; Sightseeing starts with it off, so a visit there is a date and a description.

## Recording a visit

| When | How |
|---|---|
| On the spot | Place preview → Log visit → none, few or a lot → Save |
| New place | "I was here" adds the first visit. On for current location and photo, off for a pin |
| Later | Place detail → Visits → Add |

## Conditions

Conditions show why a visit went well or badly, so they are recorded without relying on the user to type them.

| Situation | What happens |
|---|---|
| Logged now, with a signal | All conditions are filled in |
| Logged now, no signal | The visit is saved, and conditions fill in once the phone is online |
| Exact past date | Filled in from weather records for that day, if the service goes back that far |
| Month or year only | Left empty. The user can enter what they remember |

- The user can change any value. A changed visit is never overwritten, even if its date changes later.
- Rain is shown as none (under 5 mm), some (5 to 24 mm) or a lot (25 mm or more). The measured total is kept too. These limits are starting values.
- Records describe an area, not the exact spot, so a value seen on the spot is better.
- Confirm that the chosen service returns every condition for past days. Visibility is the least certain. Missing values stay empty.
- The request contains the date and the place's area rounded to about 10 km, never the exact place.

## Photos

- A visit can have any number of photos, taken on the spot or chosen from the library. They can be added when logging, while exploring, or later.
- They are visual reminders only. The app does not read their date, location or content, and they do not affect alerts, Suggest or Best places.
- Place detail shows the photos of all its visits, newest first. Opening one shows the date and what was found.
- They are saved in the collection's photo folder as reduced copies, and never uploaded. Deleting a visit deletes its copies, not the originals in the photo library.
- GeoJSON and CSV files do not include them. An export with photos would be a zip file, for later.

This is separate from adding a new place "From a photo", which does use the photo's location.

## Exploration

An exploration is one outing with several visits.

**Live:** Map → Explore → Start now.

- The map shows the closest place not logged yet, with a "Log visit" button. Use + for a new spot.
- Each visit is saved immediately, so nothing is lost if the app closes.
- Finish shows all visits together. Conditions changed there apply to every visit except those the user changed one by one.

**Past:** Map → Explore → Add a past exploration.

- Choose a date (exact or rough), the places and the amounts. Conditions fill in for an exact date. Cancel removes everything.

Exploring does not track the route. Only the marked places matter.

## Completing visits later

A visit logged quickly is marked when the amount, weather or temperature is missing. Visits waiting for a signal are not marked. Collection → "Visits to complete" lists these. Opening and saving one clears the mark, even if fields stay empty.

## Effect on other parts

- **Alerts:** none. They use the place's tags only.
- **Filters:** date, weather and temperature must all match the same visit. Terrain is checked on the place.
- **Suggest:** learns best conditions, including rain, from visits where something was found, and compares them with visits where nothing was. Year-only visits do not count toward months. Places are ordered by past results, then terrain, then distance; places never tried rank between good and poor results.
- **Import and export:** GeoJSON includes visits as a list on each place. CSV has one row per visit.

## Storage

Per collection file:

- `visits`: id, place, date, date precision (day, month, year), time, description, needs details, exploration, source of its conditions (service, user)
- `visit_conditions`: visit, field, value. See `v2-criteria.md`. A visit waiting for a signal has no rows yet
- `visit_photos`: visit, file, order
- `visit_amounts`: visit, tag, amount (0 none, 1 few, 2 a lot)

An exploration can cover several active collections. The app file remembers the one in progress; after it, each visit is stored only in its own collection.

Date and time move from `place_system_facet_values` to `visits`, and weather and temperature to `visit_conditions`. Terrain, altitude and GPS accuracy stay on the place. `places.observed_date` is no longer used.
