CREATE TABLE invites (
  id         BIGSERIAL PRIMARY KEY,
  code       TEXT NOT NULL,
  created_by BIGINT NOT NULL,
  email      TEXT NOT NULL DEFAULT '',
  uses_left  BIGINT NOT NULL DEFAULT 1,
  created_at TIMESTAMP NOT NULL
);

CREATE UNIQUE INDEX invites_code_idx ON invites (code);
