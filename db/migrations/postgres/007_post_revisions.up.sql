CREATE TABLE post_revisions (
  id         BIGSERIAL PRIMARY KEY,
  post_id    BIGINT NOT NULL,
  user_id    BIGINT NOT NULL,
  raw        TEXT NOT NULL,
  cooked     TEXT NOT NULL,
  version    BIGINT NOT NULL,
  created_at TIMESTAMP NOT NULL
);

CREATE INDEX post_revisions_post_idx ON post_revisions (post_id, version);
