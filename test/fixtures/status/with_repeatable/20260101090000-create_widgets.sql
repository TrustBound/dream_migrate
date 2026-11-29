--- migration:up
CREATE TABLE widgets (id bigint);
--- migration:down
DROP TABLE widgets;
--- migration:end
