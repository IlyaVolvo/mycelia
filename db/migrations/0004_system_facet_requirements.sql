alter table system_facet_definitions
  add column if not exists display_label text,
  add column if not exists is_searchable boolean not null default false,
  add column if not exists validation_json jsonb not null default '{}'::jsonb;

alter table taxonomy_nodes
  add column if not exists required_facet_keys text[] not null default '{}';

alter table place_system_facet_values
  add column if not exists search_text text generated always as (
    case
      when jsonb_typeof(value_json) = 'string' then value_json #>> '{}'
      else null
    end
  ) stored;

create extension if not exists pg_trgm;

create index if not exists idx_place_facet_search_text
  on place_system_facet_values using gin (lower(search_text) gin_trgm_ops)
  where search_text is not null;

update system_facet_definitions
set
  display_label = coalesce(display_label, initcap(replace(key, '_', ' '))),
  validation_json = case value_type
    when 'date' then '{"format":"date"}'::jsonb
    when 'time' then '{"format":"time"}'::jsonb
    when 'number' then '{"type":"number"}'::jsonb
    when 'enum' then '{"type":"enum"}'::jsonb
    when 'string' then '{"type":"string"}'::jsonb
    when 'boolean' then '{"type":"boolean"}'::jsonb
    else '{}'::jsonb
  end;

insert into system_facet_definitions (
  key,
  value_type,
  unit,
  enum_values,
  semantic_hint,
  display_label,
  is_searchable,
  validation_json,
  is_user_editable
)
values
  (
    'observed_time',
    'time',
    null,
    null,
    'Local time of observation',
    'Observed time',
    false,
    '{"format":"time"}'::jsonb,
    false
  ),
  (
    'searchable_description',
    'string',
    null,
    null,
    'Searchable description captured for the place',
    'Description',
    true,
    '{"type":"string"}'::jsonb,
    false
  )
on conflict (key) do update set
  display_label = excluded.display_label,
  is_searchable = excluded.is_searchable,
  validation_json = excluded.validation_json,
  updated_at = now();

update system_facet_definitions
set display_label = case key
  when 'observed_date' then 'Observed date'
  when 'weather_condition' then 'Weather'
  when 'temperature_c' then 'Temperature'
  when 'gps_accuracy_m' then 'GPS accuracy'
  when 'altitude_m' then 'Elevation'
  else display_label
end
where key in ('observed_date', 'weather_condition', 'temperature_c', 'gps_accuracy_m', 'altitude_m');