--- migration:up
INSERT INTO widget_sizes (id) VALUES ('small'), ('large')
ON CONFLICT (id) DO NOTHING;
--- migration:end
