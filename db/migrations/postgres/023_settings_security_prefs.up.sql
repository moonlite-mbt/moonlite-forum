CREATE TABLE IF NOT EXISTS site_settings (
  id BIGSERIAL PRIMARY KEY,
  setting_key TEXT NOT NULL UNIQUE,
  value TEXT NOT NULL DEFAULT '',
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS category_users (
  id BIGSERIAL PRIMARY KEY,
  category_id BIGINT NOT NULL REFERENCES categories (id) ON DELETE CASCADE,
  user_id BIGINT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  notification_level BIGINT NOT NULL DEFAULT 1,
  created_at TIMESTAMP NOT NULL,
  updated_at TIMESTAMP NOT NULL,
  UNIQUE (category_id, user_id)
);

CREATE INDEX category_users_user_idx ON category_users (user_id, notification_level);

CREATE TABLE IF NOT EXISTS tag_users (
  id BIGSERIAL PRIMARY KEY,
  tag_id BIGINT NOT NULL REFERENCES tags (id) ON DELETE CASCADE,
  user_id BIGINT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  notification_level BIGINT NOT NULL DEFAULT 1,
  created_at TIMESTAMP NOT NULL,
  updated_at TIMESTAMP NOT NULL,
  UNIQUE (tag_id, user_id)
);

CREATE INDEX tag_users_user_idx ON tag_users (user_id, notification_level);

ALTER TABLE categories ADD COLUMN topic_template TEXT NOT NULL DEFAULT '';

ALTER TABLE topics ADD COLUMN pinned_globally BOOLEAN NOT NULL DEFAULT FALSE;
UPDATE topics SET pinned_globally = TRUE WHERE pinned = TRUE;

ALTER TABLE users ADD COLUMN avatar_upload_id BIGINT NOT NULL DEFAULT 0;
ALTER TABLE users ADD COLUMN title TEXT NOT NULL DEFAULT '';
ALTER TABLE users ADD COLUMN totp_secret TEXT NOT NULL DEFAULT '';
ALTER TABLE users ADD COLUMN totp_enabled BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE users ADD COLUMN session_version BIGINT NOT NULL DEFAULT 1;
