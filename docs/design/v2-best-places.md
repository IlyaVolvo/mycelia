# Mycelia v2 Best Places

Best places answers: **which of my places are most worth going to on a given day, by my own criteria?** For mushrooms that is the chance of finding them. For another collection it can be something else, such as sights not seen yet in the right weather.

## How it differs from the other features

| | Proximity alerts | Suggest: what to go for | Best places |
|---|---|---|---|
| Question | Am I near something I care about? | What is in season today? | Where should I go? |
| Ranks | Nothing | Tags | Places |
| Decided by | Tags and distance | Best conditions of a tag | The criteria of a goal |
| Notification | When you are near | None | The evening before a good day |

Best places is the second view of the Suggest tab. Proximity alerts still use tags only.

## Goals

A goal belongs to one collection. A collection can have several, each with its own criteria and notification.

| Part | Example: Find chanterelles | Example: New places to see |
|---|---|---|
| Which places (tags, or all) | Chanterelle | Want to go |
| Must | Conditions that day | Not been yet |
| A lot | Past results | Conditions that day |
| Some | Right terrain, close by, not visited lately | Close by |
| Notification | High chance, any day | High match, weekends |

## Criteria

Each one is set to Off, Some, A lot or Must. They are stored as definitions so that more can be added later: see `v2-criteria.md`.

| Criterion | Value from 0 to 1 | Offered when |
|---|---|---|
| Conditions that day | Good 1, Fair 0.5, Not now 0, from the best conditions in `v2-suggest.md` (season, temperature, rain, humidity, visibility, wind, weather); the best of the place's matching tags | Always |
| Past results | Average amount over visits: none 0, few 0.5, a lot 1 | The collection records amounts |
| Right terrain | 1 if the place's terrain is in the best conditions, else 0 | The collection records terrain |
| Close by | 1 within 1 km, falling to 0 at 10 km | Always |
| Not visited lately | 0 if visited in the last 14 days, else 1 | Always |
| Not been yet | 1 with no visits, else 0 | Always |

## Rating

1. The score is the average of the known "Some" (weight 1) and "A lot" (weight 2) criteria. If only "Must" criteria are set, their average is used.
2. High from 0.7, Medium from 0.4, otherwise Low.
3. A "Must" at 0 makes the place Low. A "Must" that is only partly met limits it to Medium.
4. If a "Must" or "A lot" criterion is not known, the place is at most Medium, and the app says what is missing.

"Must" does not raise the score. Weather is about the same at every nearby place, so counting it would make all of them look good.

The app shows High, Medium or Low, not a percentage: a few visits cannot support one. It is called "chance" where amounts are recorded and "match" elsewhere. Limits and distances are starting values to adjust with real use.

## Screens

| Screen | Content |
|---|---|
| Best places | Day strip, conditions, goals of all active collections, places ranked with reasons for and against |
| Why this place | Every criterion with its value and importance, best days in the next 7, directions |
| Goal | Name, tags, criteria, live count of high, medium and low, notification |
| Alerts, "Good days" | Every goal with its switch and the next good day |

Without a forecast, places are still ranked and conditions count as not known.

## Good day notification

- Sent around 18:00 the evening before a day when at least one place reaches the chosen level.
- At most one a day for each goal. Optionally weekends only.
- It names the best places. Tapping it opens the ranking for that day.
- Only active collections send it.

iOS does not promise when an app may refresh in the background, and version 1 does not try. Each time the app is open and gets a forecast, it schedules local notifications for the evenings within the next 3 days, replacing the earlier ones. Later days would rest on an old forecast, so the app must be opened every few days. This needs notification permission, not "Always" location.

## Privacy

Everything is worked out on the phone. Only the forecast request leaves it (see `v2-suggest.md`).

## Storage

Per collection file:

- `goals`: id, name, tags, importance of each criterion (1 some, 2 a lot, 3 must), notify, lowest level, weekends only

Ratings are not stored.

## Not included

Finding new areas the user has never marked. Only saved places are ranked.
