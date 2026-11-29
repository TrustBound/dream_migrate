--- migration:up:disable_transaction
CREATE INDEX CONCURRENTLY widget_parts_index ON widget_parts (id);
--- migration:down
DROP INDEX CONCURRENTLY widget_parts_index;
--- migration:end
