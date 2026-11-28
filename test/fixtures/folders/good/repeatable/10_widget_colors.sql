--- migration:up
INSERT INTO widget_colors (id) VALUES ('red') ON CONFLICT DO NOTHING;
--- migration:end
