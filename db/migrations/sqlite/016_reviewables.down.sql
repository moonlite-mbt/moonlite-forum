DROP INDEX IF EXISTS reviewables_flag_idx;
DROP INDEX IF EXISTS reviewables_status_idx;
DROP TABLE IF EXISTS reviewables;

DROP INDEX IF EXISTS flags_target_idx;
CREATE TABLE flags_legacy (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  post_id    INTEGER NOT NULL REFERENCES posts (id) ON DELETE CASCADE,
  user_id    INTEGER NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  reason     TEXT NOT NULL,
  message    TEXT NOT NULL DEFAULT '',
  status     TEXT NOT NULL DEFAULT 'pending',
  handled_by INTEGER NOT NULL DEFAULT 0,
  handled_at INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL,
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
CREATE INDEX flags_status_idx ON flags (status, id);

ALTER TABLE users DROP COLUMN warnings;
