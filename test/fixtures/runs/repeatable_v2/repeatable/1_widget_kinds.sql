--- migration:up
INSERT INTO widget_kinds (id, name) VALUES ('gear', 'Gear wheel')
ON CONFLICT (id) DO UPDATE SET name = EXCLUDED.name;
--- migration:end
