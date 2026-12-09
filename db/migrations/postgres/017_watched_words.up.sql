ALTER TABLE users ADD COLUMN approved BOOLEAN NOT NULL DEFAULT TRUE;

CREATE TABLE watched_words (
  id          BIGSERIAL PRIMARY KEY,
  word        TEXT NOT NULL,
  action      TEXT NOT NULL DEFAULT 'flag',
  replacement TEXT NOT NULL DEFAULT '',
  enabled     BOOLEAN NOT NULL DEFAULT TRUE,
  created_at  TIMESTAMP NOT NULL
);

CREATE UNIQUE INDEX watched_words_word_idx ON watched_words (lower(word));
CREATE INDEX watched_words_action_idx ON watched_words (action, enabled);
