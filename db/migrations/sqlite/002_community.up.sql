ALTER TABLE users ADD COLUMN email_level INTEGER NOT NULL DEFAULT 1;
ALTER TABLE users ADD COLUMN notification_prefs TEXT NOT NULL DEFAULT '';

CREATE TABLE groups (
  id           INTEGER PRIMARY KEY AUTOINCREMENT,
  name         TEXT NOT NULL UNIQUE,
  slug         TEXT NOT NULL UNIQUE,
  color        TEXT NOT NULL DEFAULT '0088CC',
  bio          TEXT NOT NULL DEFAULT '',
  visibility   INTEGER NOT NULL DEFAULT 0,
  member_count INTEGER NOT NULL DEFAULT 0,
  created_at   INTEGER NOT NULL
);

CREATE INDEX groups_position_idx ON groups (created_at);

CREATE TABLE group_members (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  group_id   INTEGER NOT NULL REFERENCES groups (id),
  user_id    INTEGER NOT NULL REFERENCES users (id),
  created_at INTEGER NOT NULL,
  UNIQUE (group_id, user_id)
);

CREATE INDEX group_members_user_idx ON group_members (user_id);

CREATE TABLE badges (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  name        TEXT NOT NULL UNIQUE,
  slug        TEXT NOT NULL UNIQUE,
  description TEXT NOT NULL DEFAULT '',
  icon        TEXT NOT NULL DEFAULT 'award',
  color       TEXT NOT NULL DEFAULT 'E45735',
  badge_type  INTEGER NOT NULL DEFAULT 3,
  created_at  INTEGER NOT NULL
);

CREATE TABLE user_badges (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  badge_id   INTEGER NOT NULL REFERENCES badges (id),
  user_id    INTEGER NOT NULL REFERENCES users (id),
  granted_at INTEGER NOT NULL,
  UNIQUE (badge_id, user_id)
);

CREATE INDEX user_badges_user_idx ON user_badges (user_id);

CREATE TABLE drafts (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id    INTEGER NOT NULL REFERENCES users (id),
  draft_key  TEXT NOT NULL,
  title      TEXT NOT NULL DEFAULT '',
  raw        TEXT NOT NULL DEFAULT '',
  updated_at INTEGER NOT NULL,
  UNIQUE (user_id, draft_key)
);
