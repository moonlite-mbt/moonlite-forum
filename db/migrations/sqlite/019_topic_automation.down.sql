DROP INDEX IF EXISTS posts_type_idx;
ALTER TABLE posts DROP COLUMN post_type;
ALTER TABLE posts DROP COLUMN wiki;
DROP INDEX IF EXISTS topic_timers_due_idx;
DROP INDEX IF EXISTS topic_timers_topic_idx;
DROP TABLE IF EXISTS topic_timers;
