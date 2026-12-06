CREATE TABLE muted_users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL,
  muted_user_id INTEGER NOT NULL,
  created_at INTEGER NOT NULL
);

CREATE UNIQUE INDEX muted_users_pair_idx ON muted_users (user_id, muted_user_id);
