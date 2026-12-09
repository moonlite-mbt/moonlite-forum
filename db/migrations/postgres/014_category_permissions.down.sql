DROP INDEX IF EXISTS category_moderators_pair_idx;
DROP TABLE IF EXISTS category_moderators;
ALTER TABLE category_groups DROP COLUMN permission;
