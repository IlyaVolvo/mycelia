# Mycelia v2 Proximity Alerts

Rules belong to one collection. Rules run only while their collection is active (see `v2-collections.md`).

## Rule

A rule has a name, one or more tags, a distance and an on/off switch.

- **Matching:** within a category, any selected tag is enough. Across categories, every category used must match. Selecting Chanterelle, Morel and Fall means (Chanterelle or Morel) and Fall.
- **Parent tags** include all their descendants.
- **Map filters use the same matching**, so a filter can become a rule with the same results.
- **Tags only.** Visits and details (date, weather, temperature, terrain, amounts) can filter the map or feed suggestions, and the description can be searched, but neither affects alerts. Choosing what to go for by season and weather is a separate mode: `v2-suggest.md`.
- **Distance:** 200 m to 5 km, default 500 m.
- **New places** are covered automatically when their tags match.
- **Mute** on a place overrides every rule.
- **Several rules, one place:** use the largest distance and send one notification.

## When an alert is sent

1. The phone enters the distance around a matching place.
2. The place is not muted and has not alerted in the last 12 hours.
3. The notification shows the place, distance, collection, and the rule that matched.
4. Tapping it opens the map with the place selected.

A place you just created starts its 12-hour pause immediately, because you are standing there.

## iOS design

iOS lets an app monitor at most 20 regions, so only the closest places are registered:

- 19 regions for the nearest candidates across all active collections, measured to the edge of their alert distance.
- 1 region around the user. Leaving it triggers a new selection.
- Significant location changes also trigger a new selection.
- When a new selection includes a place the user is already inside, alert right away, subject to the 12-hour pause.

| Part | Responsibility |
|---|---|
| Dart | Evaluate rules and write a flat list: collection, place, coordinates, distance, notification text |
| Swift | Store the list, choose regions, apply the 12-hour pause, post notifications |

Swift can then work when iOS wakes the app in the background, without starting Flutter. Dart rewrites the list whenever a place, tag, rule, mute or active collection changes.

## Permissions

| Moment | Request |
|---|---|
| First launch | Location, "While Using" |
| First rule saved | Notifications, and location "Always" |

Without "Always", matches appear only while the app is open.

## Limits to tell the user about

- Alerts are approximate and can arrive late, especially at short distances or with weak signal.
- Force-quitting the app may stop alerts until it is opened again. Confirm this in the device check.

## Storage

Per collection file:

- `alert_rules`: name, distance, on/off, tags
- `places.alerts_muted`

Swift stores when each place last alerted, for the 12-hour pause.

## Device check

Not done yet. Use the app itself on a real iPhone, in a release build.

1. With the app closed and the phone locked, walk or drive into a 200 m, 500 m and 1 km region. Record how far away the alert arrives.
2. Repeat after a phone restart, after force-quitting, and with Low Power Mode on.
3. With 40 test places, confirm the selection changes along a drive.

Alerts should arrive reliably at 500 m. If 200 m is unreliable, raise the minimum distance.
