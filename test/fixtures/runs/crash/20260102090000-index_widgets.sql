--- migration:up:disable_transaction
CREATE INDEX CONCURRENTLY IF NOT EXISTS widgets_id_index ON widgets (id);
--- migration:down
DROP INDEX CONCURRENTLY IF EXISTS widgets_id_index;
--- migration:end
