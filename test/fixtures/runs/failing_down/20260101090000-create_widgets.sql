--- migration:up
CREATE TABLE widgets (id int);
--- migration:down
DROP TABLE widgets;
SELECT 1 / 0;
--- migration:end
