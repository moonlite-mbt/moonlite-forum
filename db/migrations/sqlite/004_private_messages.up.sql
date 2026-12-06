ALTER TABLE topics ADD COLUMN archetype TEXT NOT NULL DEFAULT 'regular';

CREATE INDEX topics_archetype_idx ON topics (archetype);
