--- migration:up:disable_transaction
CREATE INDEX CONCURRENTLY widget_color ON widgets(color);
--- migration:down
DROP INDEX widget_color;
--- migration:end
