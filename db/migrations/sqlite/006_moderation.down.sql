DROP INDEX IF EXISTS staff_logs_created_idx;
DROP TABLE IF EXISTS staff_logs;
ALTER TABLE users DROP COLUMN suspended_until;
ALTER TABLE users DROP COLUMN silenced_until;
