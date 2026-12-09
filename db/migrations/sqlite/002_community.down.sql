DROP TABLE IF EXISTS drafts;
DROP TABLE IF EXISTS user_badges;
DROP TABLE IF EXISTS badges;
DROP TABLE IF EXISTS group_members;
DROP INDEX IF EXISTS group_members_user_idx;
DROP TABLE IF EXISTS groups;
DROP INDEX IF EXISTS groups_position_idx;
ALTER TABLE users DROP COLUMN notification_prefs;
ALTER TABLE users DROP COLUMN email_level;
