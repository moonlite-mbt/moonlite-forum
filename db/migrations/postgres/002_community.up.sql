ALTER TABLE users ADD COLUMN email_level BIGINT NOT NULL DEFAULT 1;
ALTER TABLE users ADD COLUMN notification_prefs TEXT NOT NULL DEFAULT '';

CREATE TABLE groups (
  id           BIGSERIAL PRIMARY KEY,
  name         TEXT NOT NULL UNIQUE,
  slug         TEXT NOT NULL UNIQUE,
  color        TEXT NOT NULL DEFAULT '0088CC',
  bio          TEXT NOT NULL DEFAULT '',
  visibility   BIGINT NOT NULL DEFAULT 0,
  member_count BIGINT NOT NULL DEFAULT 0,
  created_at   TIMESTAMP NOT NULL
);

CREATE INDEX groups_position_idx ON groups (created_at);

CREATE TABLE group_members (
  id         BIGSERIAL PRIMARY KEY,
  group_id   BIGINT NOT NULL REFERENCES groups (id),
  user_id    BIGINT NOT NULL REFERENCES users (id),
  created_at TIMESTAMP NOT NULL,
  UNIQUE (group_id, user_id)
);

CREATE INDEX group_members_user_idx ON group_members (user_id);

CREATE TABLE badges (
  id          BIGSERIAL PRIMARY KEY,
  name        TEXT NOT NULL UNIQUE,
  slug        TEXT NOT NULL UNIQUE,
  description TEXT NOT NULL DEFAULT '',
  icon        TEXT NOT NULL DEFAULT 'award',
  color       TEXT NOT NULL DEFAULT 'E45735',
  badge_type  BIGINT NOT NULL DEFAULT 3,
  created_at  TIMESTAMP NOT NULL
);

CREATE TABLE user_badges (
  id         BIGSERIAL PRIMARY KEY,
  badge_id   BIGINT NOT NULL REFERENCES badges (id),
  user_id    BIGINT NOT NULL REFERENCES users (id),
  granted_at TIMESTAMP NOT NULL,
  UNIQUE (badge_id, user_id)
);

CREATE INDEX user_badges_user_idx ON user_badges (user_id);

CREATE TABLE drafts (
  id         BIGSERIAL PRIMARY KEY,
  user_id    BIGINT NOT NULL REFERENCES users (id),
  draft_key  TEXT NOT NULL,
  title      TEXT NOT NULL DEFAULT '',
  raw        TEXT NOT NULL DEFAULT '',
  updated_at TIMESTAMP NOT NULL,
  UNIQUE (user_id, draft_key)
);
