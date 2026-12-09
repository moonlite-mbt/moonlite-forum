ALTER TABLE categories ADD COLUMN parent_id BIGINT NOT NULL DEFAULT 0;

CREATE INDEX categories_parent_idx ON categories (parent_id);
