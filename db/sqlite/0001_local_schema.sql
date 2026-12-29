PRAGMA foreign_keys = ON;

BEGIN;

CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY NOT NULL,
  display_name TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS groups (
  id TEXT PRIMARY KEY NOT NULL,
  name TEXT NOT NULL,
  created_by_user_id TEXT NOT NULL REFERENCES users(id),
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now')),
  deleted_at TEXT,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS group_memberships (
  group_id TEXT NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  role TEXT NOT NULL CHECK (role IN ('owner', 'editor', 'viewer')),
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  PRIMARY KEY (group_id, user_id)
);

CREATE TABLE IF NOT EXISTS places (
  id TEXT PRIMARY KEY NOT NULL,
  group_id TEXT NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  description TEXT,
  observed_date TEXT,
  latitude REAL NOT NULL CHECK (latitude BETWEEN -90 AND 90),
  longitude REAL NOT NULL CHECK (longitude BETWEEN -180 AND 180),
  source_type TEXT NOT NULL DEFAULT 'tap'
    CHECK (source_type IN ('gps', 'tap', 'exif', 'import')),
  created_by_user_id TEXT NOT NULL REFERENCES users(id),
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now')),
  deleted_at TEXT,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE INDEX IF NOT EXISTS idx_places_group_updated
  ON places(group_id, updated_at DESC);
CREATE INDEX IF NOT EXISTS idx_places_group_active
  ON places(group_id) WHERE deleted_at IS NULL;

CREATE TABLE IF NOT EXISTS taxonomy_nodes (
  id TEXT PRIMARY KEY NOT NULL,
  group_id TEXT NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
  parent_id TEXT REFERENCES taxonomy_nodes(id) ON DELETE CASCADE,
  name TEXT NOT NULL CHECK (length(trim(name)) > 0),
  normalized_name TEXT NOT NULL CHECK (length(trim(normalized_name)) > 0),
  category TEXT NOT NULL CHECK (category IN ('species', 'terrain', 'condition', 'season')),
  icon_key TEXT NOT NULL,
  color TEXT,
  is_system_starter INTEGER NOT NULL DEFAULT 0 CHECK (is_system_starter IN (0, 1)),
  created_by_user_id TEXT NOT NULL REFERENCES users(id),
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now')),
  deleted_at TEXT,
  version INTEGER NOT NULL DEFAULT 1,
  CHECK (parent_id IS NULL OR parent_id != id)
);

CREATE INDEX IF NOT EXISTS idx_taxonomy_nodes_group
  ON taxonomy_nodes(group_id);
CREATE INDEX IF NOT EXISTS idx_taxonomy_nodes_parent
  ON taxonomy_nodes(parent_id);
CREATE UNIQUE INDEX IF NOT EXISTS idx_taxonomy_nodes_active_name
  ON taxonomy_nodes(group_id, ifnull(parent_id, ''), normalized_name)
  WHERE deleted_at IS NULL;

CREATE TABLE IF NOT EXISTS taxonomy_closure (
  group_id TEXT NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
  ancestor_id TEXT NOT NULL REFERENCES taxonomy_nodes(id) ON DELETE CASCADE,
  descendant_id TEXT NOT NULL REFERENCES taxonomy_nodes(id) ON DELETE CASCADE,
  depth INTEGER NOT NULL CHECK (depth >= 0),
  PRIMARY KEY (ancestor_id, descendant_id)
);

CREATE INDEX IF NOT EXISTS idx_taxonomy_closure_desc
  ON taxonomy_closure(descendant_id);
CREATE INDEX IF NOT EXISTS idx_taxonomy_closure_group_ancestor
  ON taxonomy_closure(group_id, ancestor_id);

CREATE TABLE IF NOT EXISTS place_taxonomy_tags (
  place_id TEXT NOT NULL REFERENCES places(id) ON DELETE CASCADE,
  taxonomy_node_id TEXT NOT NULL REFERENCES taxonomy_nodes(id) ON DELETE CASCADE,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  deleted_at TEXT,
  version INTEGER NOT NULL DEFAULT 1,
  PRIMARY KEY (place_id, taxonomy_node_id)
);

CREATE INDEX IF NOT EXISTS idx_place_taxonomy_node
  ON place_taxonomy_tags(taxonomy_node_id);
CREATE INDEX IF NOT EXISTS idx_place_taxonomy_active
  ON place_taxonomy_tags(place_id, taxonomy_node_id)
  WHERE deleted_at IS NULL;

CREATE TABLE IF NOT EXISTS system_facet_definitions (
  id TEXT PRIMARY KEY NOT NULL,
  key TEXT NOT NULL UNIQUE,
  value_type TEXT NOT NULL
    CHECK (value_type IN ('date', 'time', 'number', 'enum', 'string', 'boolean')),
  unit TEXT,
  enum_values TEXT CHECK (enum_values IS NULL OR json_valid(enum_values)),
  semantic_hint TEXT,
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
  is_user_editable INTEGER NOT NULL DEFAULT 0 CHECK (is_user_editable IN (0, 1)),
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS place_system_facet_values (
  place_id TEXT NOT NULL REFERENCES places(id) ON DELETE CASCADE,
  facet_definition_id TEXT NOT NULL REFERENCES system_facet_definitions(id) ON DELETE CASCADE,
  value_json TEXT NOT NULL CHECK (json_valid(value_json)),
  captured_at TEXT NOT NULL DEFAULT (datetime('now')),
  source TEXT NOT NULL DEFAULT 'device',
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now')),
  PRIMARY KEY (place_id, facet_definition_id)
);

CREATE INDEX IF NOT EXISTS idx_place_facet_definition
  ON place_system_facet_values(facet_definition_id);

CREATE TABLE IF NOT EXISTS saved_filters (
  id TEXT PRIMARY KEY NOT NULL,
  group_id TEXT NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  criteria_json TEXT NOT NULL CHECK (json_valid(criteria_json)),
  created_by_user_id TEXT NOT NULL REFERENCES users(id),
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now')),
  deleted_at TEXT,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE INDEX IF NOT EXISTS idx_saved_filters_group_active
  ON saved_filters(group_id, updated_at DESC)
  WHERE deleted_at IS NULL;

CREATE TABLE IF NOT EXISTS trails (
  id TEXT PRIMARY KEY NOT NULL,
  group_id TEXT NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  notes TEXT,
  created_by_user_id TEXT NOT NULL REFERENCES users(id),
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now')),
  deleted_at TEXT,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS trail_waypoints (
  trail_id TEXT NOT NULL REFERENCES trails(id) ON DELETE CASCADE,
  seq_no INTEGER NOT NULL CHECK (seq_no > 0),
  place_id TEXT NOT NULL REFERENCES places(id) ON DELETE CASCADE,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  PRIMARY KEY (trail_id, seq_no)
);

CREATE TABLE IF NOT EXISTS photo_assets (
  id TEXT PRIMARY KEY NOT NULL,
  place_id TEXT NOT NULL REFERENCES places(id) ON DELETE CASCADE,
  storage_uri TEXT NOT NULL UNIQUE,
  mime_type TEXT NOT NULL,
  file_size_bytes INTEGER NOT NULL CHECK (file_size_bytes >= 0),
  sha256 TEXT,
  captured_at TEXT,
  is_primary INTEGER NOT NULL DEFAULT 0 CHECK (is_primary IN (0, 1)),
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now')),
  deleted_at TEXT
);

CREATE INDEX IF NOT EXISTS idx_photo_assets_place
  ON photo_assets(place_id);
CREATE UNIQUE INDEX IF NOT EXISTS idx_photo_assets_one_primary
  ON photo_assets(place_id)
  WHERE is_primary = 1 AND deleted_at IS NULL;

INSERT INTO system_facet_definitions (
  id, key, value_type, unit, enum_values, semantic_hint
) VALUES
  ('facet-observed-date', 'observed_date', 'date', NULL, NULL, 'Observation date'),
  ('facet-observed-time', 'observed_time', 'time', NULL, NULL, 'Observation time'),
  ('facet-weather-condition', 'weather_condition', 'enum', NULL,
   '["sunny", "cloudy", "rain", "snow", "fog", "windy", "unknown"]',
   'Weather label near observation'),
  ('facet-temperature-c', 'temperature_c', 'number', 'celsius', NULL,
   'Ambient temperature in Celsius'),
  ('facet-gps-accuracy', 'gps_accuracy_m', 'number', 'meters', NULL,
   'GPS reported horizontal accuracy'),
  ('facet-altitude', 'altitude_m', 'number', 'meters', NULL,
   'Altitude if available')
ON CONFLICT (key) DO NOTHING;

PRAGMA user_version = 1;

COMMIT;