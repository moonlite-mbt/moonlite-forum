ALTER TABLE category_groups ADD COLUMN permission TEXT NOT NULL DEFAULT 'see';

CREATE TABLE category_moderators (
  id          BIGSERIAL PRIMARY KEY,
  category_id BIGINT NOT NULL,
  user_id     BIGINT NOT NULL
);

CREATE UNIQUE INDEX category_moderators_pair_idx ON category_moderators (category_id, user_id);
