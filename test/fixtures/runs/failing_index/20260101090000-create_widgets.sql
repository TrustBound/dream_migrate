--- migration:up
CREATE TABLE widgets (id bigint, color text);
--- migration:down
DROP TABLE widgets;
--- migration:end
