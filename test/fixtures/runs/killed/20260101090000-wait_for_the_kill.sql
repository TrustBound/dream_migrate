--- migration:up:disable_transaction
-- PostgreSQL notices the dropped client within 100 ms and releases the
-- session lock, so the next run does not wait for the 30-second sleep.
SET client_connection_check_interval = '100ms';
SELECT pg_sleep(30);
--- migration:down
SELECT 1;
--- migration:end
