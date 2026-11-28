--- migration:up:disable_transaction
CREATE INDEX CONCURRENTLY users_id ON users (id);
--- migration:down
DROP INDEX users_id;
--- migration:end
