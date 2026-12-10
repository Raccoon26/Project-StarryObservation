CREATE TABLE observation_attachment (
    observation_id TEXT NOT NULL REFERENCES observation(id) ON DELETE CASCADE,
    file_id TEXT NOT NULL REFERENCES file_record(id), PRIMARY KEY(observation_id, file_id)
);
CREATE INDEX plan_time_id ON plan(planned_utc, id);
CREATE INDEX result_time_id ON result(created_utc, id);
PRAGMA user_version=3;
