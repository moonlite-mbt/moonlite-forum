DROP INDEX IF EXISTS watched_words_action_idx;
DROP INDEX IF EXISTS watched_words_word_idx;
DROP TABLE IF EXISTS watched_words;
ALTER TABLE users DROP COLUMN approved;
