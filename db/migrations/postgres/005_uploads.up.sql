CREATE TABLE uploads (
  id           BIGSERIAL PRIMARY KEY,
  user_id      BIGINT NOT NULL,
  file_name    TEXT NOT NULL,
  content_type TEXT NOT NULL,
  byte_size    BIGINT NOT NULL,
  storage_key  TEXT NOT NULL UNIQUE,
  created_at   TIMESTAMP NOT NULL
);

CREATE INDEX uploads_user_idx ON uploads (user_id, created_at);
