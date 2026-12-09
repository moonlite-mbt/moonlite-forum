ALTER TABLE users ADD COLUMN warnings BIGINT NOT NULL DEFAULT 0;

CREATE TABLE flags_rebuilt (
  id          BIGSERIAL PRIMARY KEY,
  post_id     BIGINT NOT NULL DEFAULT 0,
  target_type TEXT NOT NULL DEFAULT 'post',
  target_id   BIGINT NOT NULL DEFAULT 0,
  user_id     BIGINT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  reason      TEXT NOT NULL,
  message     TEXT NOT NULL DEFAULT '',
  weight      BIGINT NOT NULL DEFAULT 1,
  status      TEXT NOT NULL DEFAULT 'pending',
  handled_by  BIGINT NOT NULL DEFAULT 0,
  handled_at  TIMESTAMP NOT NULL DEFAULT 'epoch',
  created_at  TIMESTAMP NOT NULL,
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

SELECT setval(
  pg_get_serial_sequence('flags', 'id'),
  COALESCE((SELECT MAX(id) FROM flags), 0) + 1,
  false
);

CREATE INDEX flags_status_idx ON flags (status, id);
CREATE INDEX flags_target_idx ON flags (target_type, target_id);

CREATE TABLE reviewables (
  id          BIGSERIAL PRIMARY KEY,
  target_type TEXT NOT NULL,
  target_id   BIGINT NOT NULL,
  flag_id     BIGINT NOT NULL DEFAULT 0,
  reason      TEXT NOT NULL,
  score       BIGINT NOT NULL DEFAULT 1,
  status      TEXT NOT NULL DEFAULT 'pending',
  claimed_by  BIGINT NOT NULL DEFAULT 0,
  handled_by  BIGINT NOT NULL DEFAULT 0,
  handled_at  TIMESTAMP NOT NULL DEFAULT 'epoch',
  created_at  TIMESTAMP NOT NULL
);

CREATE INDEX reviewables_status_idx ON reviewables (status, id);
CREATE UNIQUE INDEX reviewables_flag_idx ON reviewables (flag_id) WHERE flag_id > 0;
