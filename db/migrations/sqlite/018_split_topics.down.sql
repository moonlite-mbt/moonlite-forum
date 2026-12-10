DROP INDEX IF EXISTS topics_split_from_idx;
ALTER TABLE topics DROP COLUMN split_from_topic_id;
