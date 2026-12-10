CREATE TABLE IF NOT EXISTS polls (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  post_id INTEGER NOT NULL REFERENCES posts (id) ON DELETE CASCADE,
  name TEXT NOT NULL DEFAULT 'poll',
  poll_type TEXT NOT NULL DEFAULT 'regular',
  min_choices INTEGER NOT NULL DEFAULT 1,
  max_choices INTEGER NOT NULL DEFAULT 1,
  public_voters BOOLEAN NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'open',
  closes_at INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  UNIQUE (post_id, name)
);

CREATE INDEX polls_post_idx ON polls (post_id);
CREATE INDEX polls_close_idx ON polls (status, closes_at);

CREATE TABLE IF NOT EXISTS poll_options (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  poll_id INTEGER NOT NULL REFERENCES polls (id) ON DELETE CASCADE,
  option_hash TEXT NOT NULL,
  label TEXT NOT NULL,
  position INTEGER NOT NULL DEFAULT 0,
  votes_count INTEGER NOT NULL DEFAULT 0,
  UNIQUE (poll_id, option_hash)
);

CREATE INDEX poll_options_poll_idx ON poll_options (poll_id, position);

CREATE TABLE IF NOT EXISTS poll_votes (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  poll_id INTEGER NOT NULL REFERENCES polls (id) ON DELETE CASCADE,
  poll_option_id INTEGER NOT NULL REFERENCES poll_options (id) ON DELETE CASCADE,
  user_id INTEGER NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  created_at INTEGER NOT NULL,
  UNIQUE (poll_id, poll_option_id, user_id)
);

CREATE INDEX poll_votes_poll_user_idx ON poll_votes (poll_id, user_id);
