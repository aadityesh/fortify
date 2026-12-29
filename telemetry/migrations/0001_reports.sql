-- One row per install, per UTC day, per kind. settings and counters are JSON
-- objects; read them with json_extract / json_each (see telemetry/README.md).
CREATE TABLE reports (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  day         TEXT    NOT NULL,  -- UTC, "2026-12-24"
  received_at TEXT    NOT NULL,  -- ISO 8601, UTC
  install_id  TEXT    NOT NULL,  -- random UUID made by the app on opt-in
  kind        TEXT    NOT NULL,  -- "opt_in" or "daily"
  schema      INTEGER NOT NULL,
  app_version TEXT    NOT NULL,
  build       TEXT    NOT NULL,
  os_version  TEXT    NOT NULL,
  arch        TEXT    NOT NULL,
  settings    TEXT    NOT NULL,
  counters    TEXT    NOT NULL,
  UNIQUE (install_id, day, kind)
);

CREATE INDEX reports_day ON reports (day);
