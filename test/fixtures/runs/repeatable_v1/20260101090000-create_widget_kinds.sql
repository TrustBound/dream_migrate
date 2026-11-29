--- migration:up
CREATE TABLE widget_kinds (id text PRIMARY KEY, name text NOT NULL);
--- migration:down
DROP TABLE widget_kinds;
--- migration:end
