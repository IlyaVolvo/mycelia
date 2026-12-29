# Mycelia v2 Suggest

Suggest answers: **what is good to go for, when, and where?** For example: it is October, it rained this week and it is 12 °C. Which mushrooms are worth looking for, and at which of my places?

It is separate from proximity alerts:

| | Alerts | Suggest |
|---|---|---|
| Question | Am I near something I care about? | What should I go for, when and where? |
| Uses | Tags and distance | Tags, date, weather, temperature, terrain |
| Runs | In the background | When you open it |
| Result | A notification | A ranked list, with reasons |

Weather, season and terrain never affect alerts.

The Suggest tab has a second view that ranks places by the user's own criteria: `v2-best-places.md`.

## Best conditions of a tag

Any tag can have a set of best conditions. Every part is optional.

| Part | Example for Chanterelle |
|---|---|
| Months | August to November |
| Temperature range | 8 to 15 °C |
| After rain | At least 5 mm in the last 3 days |
| Weather on the day | Not set |
| Humidity | 70 % or more |
| Visibility, wind | Not set |
| Terrain | Conifer forest, mixed forest |

- Tags under it use the same conditions unless they have their own.
- They belong to the collection, like the tag. In Sightseeing, Waterfall can be best after rain, and Viewpoint when it is sunny.
- **Fill in from my finds** proposes months, temperature (the recorded range plus 2 °C on each side), humidity (plus 5 % on each side), terrain, and "after rain" if at least two thirds of those visits had it, from visits where that tag was found (few or a lot). It does not change weather, visibility or wind, and never turns "after rain" off. It also shows how many visits found nothing. With fewer than 3 finds, the app says the result is a guess.
- Starter values in templates are samples in the mocks. Real ones need checking against a reliable source for the user's region.

## Rating

Each part that is set is compared with the chosen day.

| Rating | Rule |
|---|---|
| Good | Everything fits |
| Fair | One part does not fit, it is not the season, and at least one other part fits |
| Not now | Anything else |

- Terrain does not affect the rating. It orders the places.
- The app always shows which parts fit and which do not.
- Tags with no conditions of their own are not listed.

## Screens

| Screen | Content |
|---|---|
| Suggest (tab) | Next 7 days, conditions for the chosen day, "Worth going for" and "Not now" lists from active collections |
| Suggestion | Why, what your visits show (temperature and rain when some were found, against none found), good days in the next 7, and places with the tag: best past results first, then matching terrain, then nearest. "Show these on the map" sets the map filter |
| Conditions | Enter another month, temperature, weather or rain, to plan ahead or without a signal |
| Best conditions | Editor for one tag; also opens from the tag editor |

Without a forecast, the tab asks for conditions and works the same way.

## Weather data

Suggest and the conditions of a visit (`v2-visits.md`) are the only features that need the internet. They need a daily forecast, the rainfall of the last 3 days, and past weather by date.

- Send a location rounded to about 10 km: the user's area for the forecast, the place's area and the date for a visit. Never send exact coordinates of saved places.
- Keep the last forecast on the phone, and show its age when it is old.
- Version 1 uses Open-Meteo. It needs no key, but free use is non-commercial only. Check the paid plan before selling the app.
- Visits from about the last 80 days get all conditions. Older ones come from its archive, which has no visibility.
- Apple WeatherKit remains an alternative for iPhone. Its history and limits are not confirmed.
- "Stored on this phone" in the app text must mention this request.

## Storage

Per collection file:

- `tag_best_conditions`: tag, field, check, values. See `v2-criteria.md`

App file: the last forecast.

## Limits

- Suggest says what is in season. It does not identify mushrooms or say whether they are safe to eat, and the app should say so in the Mushrooms template.
