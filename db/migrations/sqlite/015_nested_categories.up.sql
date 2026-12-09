ALTER TABLE categories ADD COLUMN parent_id INTEGER NOT NULL DEFAULT 0;

CREATE INDEX categories_parent_idx ON categories (parent_id);
