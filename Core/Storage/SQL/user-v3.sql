CREATE TABLE observation_attachment (
    observation_id TEXT NOT NULL REFERENCES observation(id) ON DELETE CASCADE,
    file_id TEXT NOT NULL REFERENCES file_record(id), PRIMARY KEY(observation_id, file_id)
);
CREATE INDEX plan_time_id ON plan(planned_utc, id);
CREATE INDEX result_time_id ON result(created_utc, id);
CREATE INDEX observation_attachment_file ON observation_attachment(file_id);
CREATE INDEX result_original_file ON result(original_file_id);
CREATE INDEX recovery_checkpoint_file ON recovery_job(checkpoint_file_id);
PRAGMA user_version=3;
