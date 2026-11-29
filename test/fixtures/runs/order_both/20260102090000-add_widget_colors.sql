--- migration:up
CREATE TABLE widget_colors (id int);
--- migration:down
DROP TABLE widget_colors;
--- migration:end
