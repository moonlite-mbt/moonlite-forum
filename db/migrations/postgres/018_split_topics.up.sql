ALTER TABLE topics ADD COLUMN split_from_topic_id BIGINT NOT NULL DEFAULT 0;

CREATE INDEX topics_split_from_idx ON topics (split_from_topic_id);
