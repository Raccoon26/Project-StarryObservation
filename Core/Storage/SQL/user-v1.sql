PRAGMA application_id=1398031189;
-- Object references deliberately permit unresolved stable IDs from another catalog version.
CREATE TABLE observation (
    id TEXT PRIMARY KEY NOT NULL, object_id TEXT, object_label TEXT,
    observed_utc REAL NOT NULL, time_zone TEXT NOT NULL, notes TEXT NOT NULL,
    latitude REAL CHECK(latitude BETWEEN -90 AND 90),
    longitude REAL CHECK(longitude BETWEEN -180 AND 180),
    CHECK((latitude IS NULL) = (longitude IS NULL))
);
CREATE INDEX observation_time_id ON observation(observed_utc DESC, id);
CREATE TABLE favorite (
    object_id TEXT PRIMARY KEY NOT NULL, object_label TEXT, saved_utc REAL NOT NULL
);
CREATE TABLE equipment (
    id TEXT PRIMARY KEY NOT NULL, kind TEXT NOT NULL, name TEXT NOT NULL, notes TEXT NOT NULL
);
CREATE TABLE plan (
    id TEXT PRIMARY KEY NOT NULL, title TEXT NOT NULL, planned_utc REAL NOT NULL,
    time_zone TEXT NOT NULL, latitude REAL CHECK(latitude BETWEEN -90 AND 90),
    longitude REAL CHECK(longitude BETWEEN -180 AND 180), notes TEXT NOT NULL,
    CHECK((latitude IS NULL) = (longitude IS NULL))
);
CREATE TABLE plan_target (
    plan_id TEXT NOT NULL REFERENCES plan(id) ON DELETE CASCADE,
    object_id TEXT NOT NULL, object_label TEXT, PRIMARY KEY(plan_id, object_id)
);
CREATE TABLE plan_equipment (
    plan_id TEXT NOT NULL REFERENCES plan(id) ON DELETE CASCADE,
    equipment_id TEXT NOT NULL REFERENCES equipment(id), PRIMARY KEY(plan_id, equipment_id)
);
CREATE TABLE capture_preset (
    id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL, settings_version INTEGER NOT NULL CHECK(settings_version > 0),
    settings_json TEXT NOT NULL CHECK(length(CAST(settings_json AS BLOB)) <= 65536)
);
PRAGMA user_version=1;
