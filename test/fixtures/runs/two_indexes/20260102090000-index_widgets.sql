--- migration:up:disable_transaction
CREATE INDEX CONCURRENTLY widgets_id_index ON widgets (id);
CREATE INDEX CONCURRENTLY widgets_color_index ON widgets (color);
--- migration:down
DROP INDEX widgets_id_index;
DROP INDEX widgets_color_index;
--- migration:end
