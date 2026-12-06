CREATE TABLE invites (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  code TEXT NOT NULL,
  created_by INTEGER NOT NULL,
  email TEXT NOT NULL DEFAULT '',
  uses_left INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL
);

CREATE UNIQUE INDEX invites_code_idx ON invites (code);
