CREATE TABLE muted_users (
  id            BIGSERIAL PRIMARY KEY,
  user_id       BIGINT NOT NULL,
  muted_user_id BIGINT NOT NULL,
  created_at    TIMESTAMP NOT NULL
);

CREATE UNIQUE INDEX muted_users_pair_idx ON muted_users (user_id, muted_user_id);
