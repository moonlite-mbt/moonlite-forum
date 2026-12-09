CREATE TABLE email_tokens (
  id         BIGSERIAL PRIMARY KEY,
  user_id    BIGINT NOT NULL,
  token      TEXT NOT NULL UNIQUE,
  kind       TEXT NOT NULL,
  expires_at TIMESTAMP NOT NULL,
  used_at    TIMESTAMP NOT NULL DEFAULT 'epoch',
  created_at TIMESTAMP NOT NULL
);

CREATE INDEX email_tokens_token_idx ON email_tokens (token);
