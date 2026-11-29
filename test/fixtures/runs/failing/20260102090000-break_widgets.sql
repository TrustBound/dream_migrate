--- migration:up
CREATE TABLE widget_colors (id int);
SELECT 1 / 0;
--- migration:down
DROP TABLE widget_colors;
--- migration:end
