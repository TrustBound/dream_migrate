--- migration:up
INSERT INTO widget_kinds (id) VALUES ('gear') ON CONFLICT DO NOTHING;
--- migration:end
