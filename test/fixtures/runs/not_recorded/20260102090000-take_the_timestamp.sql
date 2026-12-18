--- migration:up:disable_transaction
INSERT INTO _migrations (name, sha256, createdAt) VALUES ('taken', 'taken', '2026-01-02 09:00:00');
--- migration:down
SELECT 1;
--- migration:end
