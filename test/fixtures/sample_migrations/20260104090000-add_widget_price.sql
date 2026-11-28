--- migration:up
ALTER TABLE widgets ADD COLUMN price_cents bigint;
--- migration:down
ALTER TABLE widgets DROP COLUMN price_cents;
--- migration:end
