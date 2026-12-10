CREATE TABLE capture_session (
    id TEXT PRIMARY KEY NOT NULL, settings_fingerprint TEXT NOT NULL,
    selected_width INTEGER NOT NULL CHECK(selected_width > 0),
    selected_height INTEGER NOT NULL CHECK(selected_height > 0),
    output_width INTEGER CHECK(output_width > 0), output_height INTEGER CHECK(output_height > 0),
    mode TEXT NOT NULL, lens TEXT NOT NULL, format TEXT NOT NULL,
    elapsed_seconds REAL NOT NULL CHECK(elapsed_seconds >= 0),
    exposure_seconds REAL NOT NULL CHECK(exposure_seconds >= 0),
    checkpoint_version INTEGER NOT NULL CHECK(checkpoint_version > 0),
    checkpoint_utc REAL, generation TEXT CHECK(generation IN ('a','b')),
    frame_count INTEGER NOT NULL CHECK(frame_count >= 0),
    state TEXT NOT NULL CHECK(state IN ('active','recoverable','saved','needsAttention')),
    CHECK((output_width IS NULL) = (output_height IS NULL)),
    CHECK((checkpoint_utc IS NULL) = (generation IS NULL)),
    CHECK((generation IS NULL AND frame_count = 0) OR (generation IS NOT NULL AND frame_count > 0))
);
CREATE TABLE file_record (
    id TEXT PRIMARY KEY NOT NULL, storage_class TEXT NOT NULL CHECK(storage_class IN
        ('preserved','recovery','cache','workspace')),
    session_id TEXT REFERENCES capture_session(id),
    format TEXT NOT NULL, logical_bytes INTEGER NOT NULL CHECK(logical_bytes >= 0),
    checksum TEXT NOT NULL CHECK(length(checksum) = 16),
    state TEXT NOT NULL CHECK(state IN ('pending','committed','recoverable','missing','quarantined','deleteRequested')),
    CHECK(storage_class != 'recovery' OR session_id IS NOT NULL)
);
CREATE INDEX file_state_id ON file_record(state, id);
CREATE INDEX file_session_id ON file_record(session_id, id);
CREATE TABLE result (
    id TEXT PRIMARY KEY NOT NULL, session_id TEXT REFERENCES capture_session(id),
    master_file_id TEXT NOT NULL UNIQUE REFERENCES file_record(id),
    original_file_id TEXT REFERENCES file_record(id), created_utc REAL NOT NULL,
    width INTEGER NOT NULL CHECK(width > 0), height INTEGER NOT NULL CHECK(height > 0),
    export_state TEXT NOT NULL CHECK(export_state IN ('private','exported','failed'))
);
CREATE TABLE processing_record (
    id TEXT PRIMARY KEY NOT NULL, result_id TEXT NOT NULL REFERENCES result(id),
    method TEXT NOT NULL, version TEXT NOT NULL, provenance_json TEXT NOT NULL
        CHECK(length(CAST(provenance_json AS BLOB)) <= 65536)
);
CREATE TABLE recovery_job (
    session_id TEXT PRIMARY KEY NOT NULL REFERENCES capture_session(id),
    checkpoint_file_id TEXT REFERENCES file_record(id), state TEXT NOT NULL,
    updated_utc REAL NOT NULL
);
PRAGMA user_version=2;
