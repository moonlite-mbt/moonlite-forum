CREATE TABLE category_groups (
  id          BIGSERIAL PRIMARY KEY,
  category_id BIGINT NOT NULL,
  group_id    BIGINT NOT NULL
);

CREATE UNIQUE INDEX category_groups_pair_idx ON category_groups (category_id, group_id);
