ALTER TABLE topics ADD COLUMN accepted_post_id BIGINT NOT NULL DEFAULT 0;
CREATE INDEX topics_accepted_post_idx ON topics (accepted_post_id);

ALTER TABLE users ADD COLUMN solutions_count BIGINT NOT NULL DEFAULT 0;

ALTER TABLE topic_users ADD COLUMN bookmark_name TEXT NOT NULL DEFAULT '';
ALTER TABLE topic_users ADD COLUMN bookmark_reminder_at BIGINT NOT NULL DEFAULT 0;
ALTER TABLE topic_users ADD COLUMN bookmark_reminder_sent BOOLEAN NOT NULL DEFAULT FALSE;
CREATE INDEX topic_users_reminder_idx ON topic_users (bookmark_reminder_at, bookmark_reminder_sent);

CREATE TABLE IF NOT EXISTS post_reactions (
  id BIGSERIAL PRIMARY KEY,
  post_id BIGINT NOT NULL REFERENCES posts (id) ON DELETE CASCADE,
  user_id BIGINT NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  reaction TEXT NOT NULL,
  created_at TIMESTAMP NOT NULL,
  UNIQUE (post_id, user_id, reaction)
);

CREATE INDEX post_reactions_post_idx ON post_reactions (post_id);
CREATE INDEX post_reactions_user_idx ON post_reactions (user_id);
