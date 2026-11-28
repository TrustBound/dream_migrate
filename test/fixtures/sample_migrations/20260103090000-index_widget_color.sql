--- migration:up:disable_transaction
CREATE INDEX CONCURRENTLY IF NOT EXISTS widgets_color_index
  ON widgets (color);
--- migration:down
DROP INDEX CONCURRENTLY IF EXISTS widgets_color_index;
--- migration:end
