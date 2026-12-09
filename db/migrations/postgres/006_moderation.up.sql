ALTER TABLE users ADD COLUMN silenced_until BIGINT NOT NULL DEFAULT 0;
ALTER TABLE users ADD COLUMN suspended_until BIGINT NOT NULL DEFAULT 0;

CREATE TABLE staff_logs (
  id          BIGSERIAL PRIMARY KEY,
  actor_id    BIGINT NOT NULL,
  action      TEXT NOT NULL,
  target_type TEXT NOT NULL,
  target_id   BIGINT NOT NULL,
  details     TEXT NOT NULL DEFAULT '',
  created_at  TIMESTAMP NOT NULL
);

CREATE INDEX staff_logs_created_idx ON staff_logs (created_at);
