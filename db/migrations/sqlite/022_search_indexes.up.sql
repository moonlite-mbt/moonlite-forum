CREATE INDEX posts_search_idx ON posts (deleted, post_type, created_at);
CREATE INDEX topics_search_idx ON topics (archetype, deleted, category_id, accepted_post_id, closed, archived, last_posted_at);
