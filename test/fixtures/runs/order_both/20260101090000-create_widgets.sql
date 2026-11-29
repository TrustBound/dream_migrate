--- migration:up
CREATE TABLE widgets (id int);
--- migration:down
DROP TABLE widgets;
--- migration:end
