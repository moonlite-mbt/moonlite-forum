CREATE TABLE email_logs (
  id         BIGSERIAL PRIMARY KEY,
  user_id    BIGINT NOT NULL DEFAULT 0,
  recipient  TEXT NOT NULL,
  email_type TEXT NOT NULL,
  subject    TEXT NOT NULL,
  body       TEXT NOT NULL,
  status     TEXT NOT NULL DEFAULT 'logged',
  detail     TEXT NOT NULL DEFAULT '',
  created_at TIMESTAMP NOT NULL
);

CREATE INDEX email_logs_user_idx ON email_logs (user_id, created_at);
