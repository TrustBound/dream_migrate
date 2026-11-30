--- migration:up
CREATE TABLE users (id bigint PRIMARY KEY, email text NOT NULL);
--- migration:down
DROP TABLE users;
--- migration:end
