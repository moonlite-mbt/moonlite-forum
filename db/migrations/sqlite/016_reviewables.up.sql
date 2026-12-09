ALTER TABLE users ADD COLUMN warnings INTEGER NOT NULL DEFAULT 0;

CREATE TABLE flags_rebuilt (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  post_id    INTEGER NOT NULL DEFAULT 0,
  target_type TEXT NOT NULL DEFAULT 'post',
  target_id  INTEGER NOT NULL DEFAULT 0,
  user_id    INTEGER NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  reason     TEXT NOT NULL,
  message    TEXT NOT NULL DEFAULT '',
  weight     INTEGER NOT NULL DEFAULT 1,
  status     TEXT NOT NULL DEFAULT 'pending',
  handled_by INTEGER NOT NULL DEFAULT 0,
  handled_at INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL,
  UNIQUE (target_type, target_id, user_id)
);

INSERT INTO flags_rebuilt (
  id, post_id, target_type, target_id, user_id, reason, message, weight,
  status, handled_by, handled_at, created_at
)
SELECT id, post_id, 'post', post_id, user_id, reason, message, 1,
       status, handled_by, handled_at, created_at
FROM flags;

DROP TABLE flags;
ALTER TABLE flags_rebuilt RENAME TO flags;
CREATE INDEX flags_status_idx ON flags (status, id);
CREATE INDEX flags_target_idx ON flags (target_type, target_id);

CREATE TABLE reviewables (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  target_type TEXT NOT NULL,
  target_id  INTEGER NOT NULL,
  flag_id    INTEGER NOT NULL DEFAULT 0,
  reason     TEXT NOT NULL,
  score      INTEGER NOT NULL DEFAULT 1,
  status     TEXT NOT NULL DEFAULT 'pending',
  claimed_by INTEGER NOT NULL DEFAULT 0,
  handled_by INTEGER NOT NULL DEFAULT 0,
  handled_at INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL
);

CREATE INDEX reviewables_status_idx ON reviewables (status, id);
CREATE UNIQUE INDEX reviewables_flag_idx ON reviewables (flag_id) WHERE flag_id > 0;
