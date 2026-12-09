DROP INDEX IF EXISTS reviewables_flag_idx;
DROP INDEX IF EXISTS reviewables_status_idx;
DROP TABLE IF EXISTS reviewables;

DROP INDEX IF EXISTS flags_target_idx;

CREATE TABLE flags_legacy (
  id         BIGSERIAL PRIMARY KEY,
  post_id    BIGINT NOT NULL REFERENCES posts (id) ON DELETE CASCADE,
  user_id    BIGINT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  reason     TEXT NOT NULL,
  message    TEXT NOT NULL DEFAULT '',
  status     TEXT NOT NULL DEFAULT 'pending',
  handled_by BIGINT NOT NULL DEFAULT 0,
  handled_at TIMESTAMP NOT NULL DEFAULT 'epoch',
  created_at TIMESTAMP NOT NULL,
  UNIQUE (post_id, user_id)
);

INSERT INTO flags_legacy (
  id, post_id, user_id, reason, message, status, handled_by, handled_at, created_at
)
SELECT id, post_id, user_id, reason, message, status, handled_by, handled_at, created_at
FROM flags
WHERE target_type = 'post';

DROP TABLE flags;
ALTER TABLE flags_legacy RENAME TO flags;

SELECT setval(
  pg_get_serial_sequence('flags', 'id'),
  COALESCE((SELECT MAX(id) FROM flags), 0) + 1,
  false
);

CREATE INDEX flags_status_idx ON flags (status, id);

ALTER TABLE users DROP COLUMN warnings;
