--- migration:up
CREATE TABLE notes (id int);
--- migration:dwon
DROP TABLE notes;
--- migration:end
