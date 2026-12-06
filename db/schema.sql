-- Snapshot of db/migrations/sqlite/*.up.sql.
-- Migrations are the source of truth; this file documents the shape.

CREATE TABLE users (
  id            INTEGER PRIMARY KEY AUTOINCREMENT,
  username      TEXT NOT NULL UNIQUE,
  email         TEXT NOT NULL UNIQUE,
  name          TEXT NOT NULL DEFAULT '',
  password_hash TEXT NOT NULL,
  bio           TEXT NOT NULL DEFAULT '',
  location      TEXT NOT NULL DEFAULT '',
  website       TEXT NOT NULL DEFAULT '',
  admin         BOOLEAN NOT NULL DEFAULT 0,
  moderator     BOOLEAN NOT NULL DEFAULT 0,
  trust_level   INTEGER NOT NULL DEFAULT 0,
  topic_count   INTEGER NOT NULL DEFAULT 0,
  post_count    INTEGER NOT NULL DEFAULT 0,
  likes_given   INTEGER NOT NULL DEFAULT 0,
  likes_received INTEGER NOT NULL DEFAULT 0,
  created_at    INTEGER NOT NULL,
  last_seen_at  INTEGER NOT NULL DEFAULT 0
);

CREATE INDEX users_created_idx ON users (created_at);

CREATE TABLE categories (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  name        TEXT NOT NULL UNIQUE,
  slug        TEXT NOT NULL UNIQUE,
  color       TEXT NOT NULL DEFAULT '0088CC',
  description TEXT NOT NULL DEFAULT '',
  position    INTEGER NOT NULL DEFAULT 0,
  topic_count INTEGER NOT NULL DEFAULT 0,
  post_count  INTEGER NOT NULL DEFAULT 0,
  created_at  INTEGER NOT NULL
);

CREATE TABLE topics (
  id                  INTEGER PRIMARY KEY AUTOINCREMENT,
  title               TEXT NOT NULL,
  slug                TEXT NOT NULL,
  category_id         INTEGER NOT NULL REFERENCES categories (id),
  user_id             INTEGER NOT NULL REFERENCES users (id),
  posts_count         INTEGER NOT NULL DEFAULT 0,
  reply_count         INTEGER NOT NULL DEFAULT 0,
  like_count          INTEGER NOT NULL DEFAULT 0,
  views               INTEGER NOT NULL DEFAULT 0,
  highest_post_number INTEGER NOT NULL DEFAULT 0,
  last_posted_at      INTEGER NOT NULL,
  created_at          INTEGER NOT NULL,
  updated_at          INTEGER NOT NULL,
  pinned              BOOLEAN NOT NULL DEFAULT 0,
  closed              BOOLEAN NOT NULL DEFAULT 0,
  archived            BOOLEAN NOT NULL DEFAULT 0,
  deleted             BOOLEAN NOT NULL DEFAULT 0,
  excerpt             TEXT NOT NULL DEFAULT '',
  slow_mode_seconds   INTEGER NOT NULL DEFAULT 0
);

CREATE INDEX topics_listing_idx ON topics (deleted, pinned, last_posted_at);
CREATE INDEX topics_category_idx ON topics (category_id, deleted, last_posted_at);
CREATE INDEX topics_author_idx ON topics (user_id, id);

CREATE TABLE posts (
  id                    INTEGER PRIMARY KEY AUTOINCREMENT,
  topic_id              INTEGER NOT NULL REFERENCES topics (id) ON DELETE CASCADE,
  user_id               INTEGER NOT NULL REFERENCES users (id),
  post_number           INTEGER NOT NULL,
  raw                   TEXT NOT NULL,
  cooked                TEXT NOT NULL,
  reply_to_post_number  INTEGER NOT NULL DEFAULT 0,
  like_count            INTEGER NOT NULL DEFAULT 0,
  reads                 INTEGER NOT NULL DEFAULT 0,
  word_count            INTEGER NOT NULL DEFAULT 0,
  version               INTEGER NOT NULL DEFAULT 1,
  deleted               BOOLEAN NOT NULL DEFAULT 0,
  created_at            INTEGER NOT NULL,
  updated_at            INTEGER NOT NULL
);

CREATE INDEX posts_topic_idx ON posts (topic_id, post_number);
CREATE INDEX posts_author_idx ON posts (user_id, id);

CREATE TABLE topic_users (
  id                    INTEGER PRIMARY KEY AUTOINCREMENT,
  topic_id              INTEGER NOT NULL REFERENCES topics (id) ON DELETE CASCADE,
  user_id               INTEGER NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  last_read_post_number INTEGER NOT NULL DEFAULT 0,
  notification_level    INTEGER NOT NULL DEFAULT 1,
  bookmarked            BOOLEAN NOT NULL DEFAULT 0,
  created_at            INTEGER NOT NULL,
  updated_at            INTEGER NOT NULL,
  UNIQUE (topic_id, user_id)
);

CREATE INDEX topic_users_user_idx ON topic_users (user_id, bookmarked);

CREATE TABLE post_actions (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  post_id     INTEGER NOT NULL REFERENCES posts (id) ON DELETE CASCADE,
  user_id     INTEGER NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  action_type TEXT NOT NULL,
  created_at  INTEGER NOT NULL,
  UNIQUE (post_id, user_id, action_type)
);

CREATE INDEX post_actions_user_idx ON post_actions (user_id, action_type);

CREATE TABLE flags (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  post_id    INTEGER NOT NULL REFERENCES posts (id) ON DELETE CASCADE,
  user_id    INTEGER NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  reason     TEXT NOT NULL,
  message    TEXT NOT NULL DEFAULT '',
  status     TEXT NOT NULL DEFAULT 'pending',
  handled_by INTEGER NOT NULL DEFAULT 0,
  handled_at INTEGER NOT NULL DEFAULT 0,
  created_at INTEGER NOT NULL,
  UNIQUE (post_id, user_id)
);

CREATE INDEX flags_status_idx ON flags (status, id);

CREATE TABLE notifications (
  id                INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id           INTEGER NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  notification_type TEXT NOT NULL,
  topic_id          INTEGER NOT NULL DEFAULT 0,
  post_id           INTEGER NOT NULL DEFAULT 0,
  actor_id          INTEGER NOT NULL DEFAULT 0,
  read              BOOLEAN NOT NULL DEFAULT 0,
  created_at        INTEGER NOT NULL
);

CREATE INDEX notifications_user_idx ON notifications (user_id, read, id);

CREATE TABLE tags (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  name        TEXT NOT NULL UNIQUE,
  topic_count INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE topic_tags (
  topic_id INTEGER NOT NULL REFERENCES topics (id) ON DELETE CASCADE,
  tag_id   INTEGER NOT NULL REFERENCES tags (id) ON DELETE CASCADE,
  PRIMARY KEY (topic_id, tag_id)
);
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
CREATE TABLE email_logs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL DEFAULT 0,
  recipient TEXT NOT NULL,
  email_type TEXT NOT NULL,
  subject TEXT NOT NULL,
  body TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'logged',
  detail TEXT NOT NULL DEFAULT '',
  created_at INTEGER NOT NULL
);

CREATE INDEX email_logs_user_idx ON email_logs (user_id, created_at);
ALTER TABLE topics ADD COLUMN archetype TEXT NOT NULL DEFAULT 'regular';

CREATE INDEX topics_archetype_idx ON topics (archetype);
CREATE TABLE uploads (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL,
  file_name TEXT NOT NULL,
  content_type TEXT NOT NULL,
  byte_size INTEGER NOT NULL,
  storage_key TEXT NOT NULL UNIQUE,
  created_at INTEGER NOT NULL
);

CREATE INDEX uploads_user_idx ON uploads (user_id, created_at);
ALTER TABLE users ADD COLUMN silenced_until INTEGER NOT NULL DEFAULT 0;
ALTER TABLE users ADD COLUMN suspended_until INTEGER NOT NULL DEFAULT 0;

CREATE TABLE staff_logs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  actor_id INTEGER NOT NULL,
  action TEXT NOT NULL,
  target_type TEXT NOT NULL,
  target_id INTEGER NOT NULL,
  details TEXT NOT NULL DEFAULT '',
  created_at INTEGER NOT NULL
);

CREATE INDEX staff_logs_created_idx ON staff_logs (created_at);

CREATE TABLE post_revisions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  post_id INTEGER NOT NULL,
  user_id INTEGER NOT NULL,
  raw TEXT NOT NULL,
  cooked TEXT NOT NULL,
  version INTEGER NOT NULL,
  created_at INTEGER NOT NULL
);

CREATE TABLE muted_users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id INTEGER NOT NULL,
  muted_user_id INTEGER NOT NULL,
  created_at INTEGER NOT NULL
);

CREATE TABLE invites (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  code TEXT NOT NULL,
  created_by INTEGER NOT NULL,
  email TEXT NOT NULL DEFAULT '',
  uses_left INTEGER NOT NULL DEFAULT 1,
  created_at INTEGER NOT NULL
);

CREATE TABLE api_keys (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  key_hash TEXT NOT NULL,
  prefix TEXT NOT NULL,
  user_id INTEGER NOT NULL,
  name TEXT NOT NULL,
  scopes TEXT NOT NULL DEFAULT 'read',
  created_at INTEGER NOT NULL,
  last_used_at INTEGER NOT NULL DEFAULT 0,
  revoked BOOLEAN NOT NULL DEFAULT 0
);

CREATE TABLE category_groups (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  category_id INTEGER NOT NULL,
  group_id INTEGER NOT NULL
);
