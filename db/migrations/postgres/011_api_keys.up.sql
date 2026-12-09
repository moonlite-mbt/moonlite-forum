CREATE TABLE api_keys (
  id           BIGSERIAL PRIMARY KEY,
  key_hash     TEXT NOT NULL,
  prefix       TEXT NOT NULL,
  user_id      BIGINT NOT NULL,
  name         TEXT NOT NULL,
  scopes       TEXT NOT NULL DEFAULT 'read',
  created_at   TIMESTAMP NOT NULL,
  last_used_at TIMESTAMP NOT NULL DEFAULT 'epoch',
  revoked      BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE INDEX api_keys_user_idx ON api_keys (user_id, revoked);
