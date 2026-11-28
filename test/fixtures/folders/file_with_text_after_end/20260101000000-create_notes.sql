--- migration:up
CREATE TABLE notes (id int);
--- migration:down
DROP TABLE notes;
--- migration:end
DROP TABLE notes;
