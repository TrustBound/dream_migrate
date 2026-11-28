--- migration:up
INSERT INTO widget_kinds (id, name)
VALUES ('gear', 'Gear'), ('spring', 'Spring')
ON CONFLICT (id) DO UPDATE SET name = EXCLUDED.name;
--- migration:end
