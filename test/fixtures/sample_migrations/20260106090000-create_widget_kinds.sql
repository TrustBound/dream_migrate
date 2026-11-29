--- migration:up
CREATE TABLE widget_kinds (id text PRIMARY KEY, name text NOT NULL);
CREATE TABLE widget_sizes (id text PRIMARY KEY);
--- migration:down
DROP TABLE widget_sizes;
DROP TABLE widget_kinds;
--- migration:end
