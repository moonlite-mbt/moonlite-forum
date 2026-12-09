CREATE TABLE users (
  id             BIGSERIAL PRIMARY KEY,
  username       TEXT NOT NULL UNIQUE,
  email          TEXT NOT NULL UNIQUE,
  name           TEXT NOT NULL DEFAULT '',
  password_hash  TEXT NOT NULL,
  bio            TEXT NOT NULL DEFAULT '',
  location       TEXT NOT NULL DEFAULT '',
  website        TEXT NOT NULL DEFAULT '',
  admin          BOOLEAN NOT NULL DEFAULT FALSE,
  moderator      BOOLEAN NOT NULL DEFAULT FALSE,
  trust_level    BIGINT NOT NULL DEFAULT 0,
  topic_count    BIGINT NOT NULL DEFAULT 0,
  post_count     BIGINT NOT NULL DEFAULT 0,
  likes_given    BIGINT NOT NULL DEFAULT 0,
  likes_received BIGINT NOT NULL DEFAULT 0,
  created_at     TIMESTAMP NOT NULL,
  last_seen_at   TIMESTAMP NOT NULL DEFAULT 'epoch'
);

CREATE INDEX users_created_idx ON users (created_at);

CREATE TABLE categories (
  id          BIGSERIAL PRIMARY KEY,
  name        TEXT NOT NULL UNIQUE,
  slug        TEXT NOT NULL UNIQUE,
  color       TEXT NOT NULL DEFAULT '0088CC',
  description TEXT NOT NULL DEFAULT '',
  position    BIGINT NOT NULL DEFAULT 0,
  topic_count BIGINT NOT NULL DEFAULT 0,
  post_count  BIGINT NOT NULL DEFAULT 0,
  created_at  TIMESTAMP NOT NULL
);

CREATE TABLE topics (
  id                  BIGSERIAL PRIMARY KEY,
  title               TEXT NOT NULL,
  slug                TEXT NOT NULL,
  category_id         BIGINT NOT NULL REFERENCES categories (id),
  user_id             BIGINT NOT NULL REFERENCES users (id),
  posts_count         BIGINT NOT NULL DEFAULT 0,
  reply_count         BIGINT NOT NULL DEFAULT 0,
  like_count          BIGINT NOT NULL DEFAULT 0,
  views               BIGINT NOT NULL DEFAULT 0,
  highest_post_number BIGINT NOT NULL DEFAULT 0,
  last_posted_at      TIMESTAMP NOT NULL,
  created_at          TIMESTAMP NOT NULL,
  updated_at          TIMESTAMP NOT NULL,
  pinned              BOOLEAN NOT NULL DEFAULT FALSE,
  closed              BOOLEAN NOT NULL DEFAULT FALSE,
  archived            BOOLEAN NOT NULL DEFAULT FALSE,
  deleted             BOOLEAN NOT NULL DEFAULT FALSE,
  excerpt             TEXT NOT NULL DEFAULT ''
);

CREATE INDEX topics_listing_idx ON topics (deleted, pinned, last_posted_at);
CREATE INDEX topics_category_idx ON topics (category_id, deleted, last_posted_at);
CREATE INDEX topics_author_idx ON topics (user_id, id);

CREATE TABLE posts (
  id                   BIGSERIAL PRIMARY KEY,
  topic_id             BIGINT NOT NULL REFERENCES topics (id) ON DELETE CASCADE,
  user_id              BIGINT NOT NULL REFERENCES users (id),
  post_number          BIGINT NOT NULL,
  raw                  TEXT NOT NULL,
  cooked               TEXT NOT NULL,
  reply_to_post_number BIGINT NOT NULL DEFAULT 0,
  like_count           BIGINT NOT NULL DEFAULT 0,
  reads                BIGINT NOT NULL DEFAULT 0,
  word_count           BIGINT NOT NULL DEFAULT 0,
  version              BIGINT NOT NULL DEFAULT 1,
  deleted              BOOLEAN NOT NULL DEFAULT FALSE,
  created_at           TIMESTAMP NOT NULL,
  updated_at           TIMESTAMP NOT NULL
);

CREATE INDEX posts_topic_idx ON posts (topic_id, post_number);
CREATE INDEX posts_author_idx ON posts (user_id, id);

CREATE TABLE topic_users (
  id                    BIGSERIAL PRIMARY KEY,
  topic_id              BIGINT NOT NULL REFERENCES topics (id) ON DELETE CASCADE,
  user_id               BIGINT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  last_read_post_number BIGINT NOT NULL DEFAULT 0,
  notification_level    BIGINT NOT NULL DEFAULT 1,
  bookmarked            BOOLEAN NOT NULL DEFAULT FALSE,
  created_at            TIMESTAMP NOT NULL,
  updated_at            TIMESTAMP NOT NULL,
  UNIQUE (topic_id, user_id)
);

CREATE INDEX topic_users_user_idx ON topic_users (user_id, bookmarked);

CREATE TABLE post_actions (
  id          BIGSERIAL PRIMARY KEY,
  post_id     BIGINT NOT NULL REFERENCES posts (id) ON DELETE CASCADE,
  user_id     BIGINT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  action_type TEXT NOT NULL,
  created_at  TIMESTAMP NOT NULL,
  UNIQUE (post_id, user_id, action_type)
);

CREATE INDEX post_actions_user_idx ON post_actions (user_id, action_type);

CREATE TABLE flags (
  id         BIGSERIAL PRIMARY KEY,
  post_id    BIGINT NOT NULL REFERENCES posts (id) ON DELETE CASCADE,
  user_id    BIGINT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  reason     TEXT NOT NULL,
  message    TEXT NOT NULL DEFAULT '',
  status     TEXT NOT NULL DEFAULT 'pending',
  handled_by BIGINT NOT NULL DEFAULT 0,
  handled_at TIMESTAMP NOT NULL DEFAULT 'epoch',
  created_at TIMESTAMP NOT NULL,
  UNIQUE (post_id, user_id)
);

CREATE INDEX flags_status_idx ON flags (status, id);

CREATE TABLE notifications (
  id                BIGSERIAL PRIMARY KEY,
  user_id           BIGINT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  notification_type TEXT NOT NULL,
  topic_id          BIGINT NOT NULL DEFAULT 0,
  post_id           BIGINT NOT NULL DEFAULT 0,
  actor_id          BIGINT NOT NULL DEFAULT 0,
  read              BOOLEAN NOT NULL DEFAULT FALSE,
  created_at        TIMESTAMP NOT NULL
);

CREATE INDEX notifications_user_idx ON notifications (user_id, read, id);

CREATE TABLE tags (
  id          BIGSERIAL PRIMARY KEY,
  name        TEXT NOT NULL UNIQUE,
  topic_count BIGINT NOT NULL DEFAULT 0
);

CREATE TABLE topic_tags (
  topic_id BIGINT NOT NULL REFERENCES topics (id) ON DELETE CASCADE,
  tag_id   BIGINT NOT NULL REFERENCES tags (id) ON DELETE CASCADE,
  PRIMARY KEY (topic_id, tag_id)
);
