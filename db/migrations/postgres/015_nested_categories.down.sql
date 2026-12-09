DROP INDEX IF EXISTS categories_parent_idx;
ALTER TABLE categories DROP COLUMN parent_id;
