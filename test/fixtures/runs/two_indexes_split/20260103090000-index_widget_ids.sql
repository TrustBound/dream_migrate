--- migration:up:disable_transaction
CREATE INDEX CONCURRENTLY widgets_id_index ON widgets (id);
--- migration:down
DROP INDEX widgets_id_index;
--- migration:end
