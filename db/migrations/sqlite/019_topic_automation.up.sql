CREATE TABLE IF NOT EXISTS topic_timers (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  topic_id INTEGER NOT NULL REFERENCES topics (id) ON DELETE CASCADE,
  user_id INTEGER NOT NULL REFERENCES users (id),
  timer_type TEXT NOT NULL DEFAULT 'close',
  execute_at INTEGER NOT NULL,
  created_at INTEGER NOT NULL
);

CREATE INDEX topic_timers_topic_idx ON topic_timers (topic_id);
CREATE INDEX topic_timers_due_idx ON topic_timers (execute_at);

ALTER TABLE posts ADD COLUMN wiki BOOLEAN NOT NULL DEFAULT 0;
ALTER TABLE posts ADD COLUMN post_type INTEGER NOT NULL DEFAULT 1;

CREATE INDEX posts_type_idx ON posts (post_type, deleted);
