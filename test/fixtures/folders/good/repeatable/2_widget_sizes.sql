--- migration:up
INSERT INTO widget_sizes (id) VALUES ('small') ON CONFLICT DO NOTHING;
--- migration:end
