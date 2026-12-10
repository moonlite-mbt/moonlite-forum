CREATE TABLE IF NOT EXISTS site_settings (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  setting_key TEXT NOT NULL UNIQUE,
  value TEXT NOT NULL DEFAULT '',
  updated_at INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS category_users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  category_id INTEGER NOT NULL REFERENCES categories (id) ON DELETE CASCADE,
  user_id INTEGER NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  notification_level INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  UNIQUE (category_id, user_id)
);

CREATE INDEX category_users_user_idx ON category_users (user_id, notification_level);

CREATE TABLE IF NOT EXISTS tag_users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  tag_id INTEGER NOT NULL REFERENCES tags (id) ON DELETE CASCADE,
  user_id INTEGER NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  notification_level INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  UNIQUE (tag_id, user_id)
);

CREATE INDEX tag_users_user_idx ON tag_users (user_id, notification_level);

ALTER TABLE categories ADD COLUMN topic_template TEXT NOT NULL DEFAULT '';

ALTER TABLE topics ADD COLUMN pinned_globally BOOLEAN NOT NULL DEFAULT 0;
UPDATE topics SET pinned_globally = TRUE WHERE pinned = TRUE;

ALTER TABLE users ADD COLUMN avatar_upload_id INTEGER NOT NULL DEFAULT 0;
ALTER TABLE users ADD COLUMN title TEXT NOT NULL DEFAULT '';
ALTER TABLE users ADD COLUMN totp_secret TEXT NOT NULL DEFAULT '';
ALTER TABLE users ADD COLUMN totp_enabled BOOLEAN NOT NULL DEFAULT 0;
ALTER TABLE users ADD COLUMN session_version INTEGER NOT NULL DEFAULT 1;
