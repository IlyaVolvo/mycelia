# Mycelia v2 Conditions and Criteria: Adding New Ones

Question: new conditions and criteria are added in code at first. Can users later add them by describing them, without a code change?

**Yes, if they are stored as definitions from the start.** The code then holds a few general checks, and each criterion is a small record that uses one of them. This costs little now and avoids a rewrite later.

## Two parts

**Field:** something the app knows about a visit, a place or a day.

```json
{ "id": "humidity", "label": "Humidity", "unit": "%", "type": "number",
  "belongs_to": "visit", "source": "weather.humidity" }
```

**Criterion:** a field, a check and its values.

```json
{ "id": "humid_air", "label": "Humid air", "field": "humidity",
  "check": "between", "from": 70, "to": 100, "fade": 10 }
```

A goal then gives each criterion an importance: some, a lot or must.

## Checks

A few checks cover every criterion designed so far.

| Check | Existing use |
|---|---|
| between, at least, at most (with an optional gradual fade) | Temperature, humidity, visibility, wind, rain, distance |
| is one of | Weather, terrain, months, tags |
| days since | Not visited lately |
| count | Not been yet |
| average of past results | Past results |

Every check returns 0 to 1, or "not known". The rating rules in `v2-best-places.md` do not change when a criterion is added.

## What needs code

| Adding | Code needed? |
|---|---|
| A criterion on an existing field, such as "wind under 15 km/h" | No |
| A field the user fills in, such as "Ground: dry, damp, wet" | No |
| A weather value the chosen service already returns, such as pressure | No, if the source name is in the app's list |
| A new data source, such as tides, soil moisture or snow reports | Yes, one connector. After that, no |
| A new kind of check, such as "3 frost nights in a row" | Yes, one check. After that, no |

## Steps

1. **Now: definitions in the app.** Fields and criteria are a file shipped with the app. Only developers change it.
2. **Next: a form.** "New criterion": choose a field, a check and values, with a live count of matching places. The same definitions can be imported and exported with a collection.
3. **Later: plain words.** The user writes "cool damp mornings, two or three days after rain". A language model turns it into the definition from step 2, and the user checks it in the form before saving.

Step 3 only fills in the form. The model never rates places, so ratings stay explainable and work offline. It could run on the phone where available, or online with the user's agreement. Decide that when step 2 is in use.

## Limits

- No formulas or scripts written by users. They are hard to explain and test, and unsafe to import from others.
- Unknown fields or checks in an imported file are kept but skipped, and the app says so.
- More criteria do not mean better ratings. With few visits, start with 3 to 5.

## Storage

- `field_definitions` and `criterion_definitions` per collection, starting from the app's file.
- Visit conditions are rows, not columns: `visit_conditions` (visit, field, value, source: service or user). A new field needs no schema change.
- `goal_criteria` points to a criterion definition.
