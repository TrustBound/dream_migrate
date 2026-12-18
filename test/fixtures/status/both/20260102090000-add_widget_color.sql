--- migration:up
ALTER TABLE widgets ADD COLUMN color text;
--- migration:down
ALTER TABLE widgets DROP COLUMN color;
--- migration:end
