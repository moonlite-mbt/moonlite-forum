ALTER TABLE users ADD COLUMN approved INTEGER NOT NULL DEFAULT 1;

CREATE TABLE watched_words (
  id          INTEGER PRIMARY KEY AUTOINCREMENT,
  word        TEXT NOT NULL,
  action      TEXT NOT NULL DEFAULT 'flag',
  replacement TEXT NOT NULL DEFAULT '',
  enabled     BOOLEAN NOT NULL DEFAULT 1,
  created_at  INTEGER NOT NULL
);

CREATE UNIQUE INDEX watched_words_word_idx ON watched_words (lower(word));
CREATE INDEX watched_words_action_idx ON watched_words (action, enabled);
