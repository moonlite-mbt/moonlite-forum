CREATE TABLE category_groups (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  category_id INTEGER NOT NULL,
  group_id INTEGER NOT NULL
);

CREATE UNIQUE INDEX category_groups_pair_idx ON category_groups (category_id, group_id);
