--- migration:up
CREATE FUNCTION widget_order_count(widget bigint) RETURNS bigint AS $$
  SELECT count(*) FROM widgets WHERE id = widget;
$$ LANGUAGE sql;
--- migration:down
DROP FUNCTION widget_order_count(bigint);
--- migration:end

