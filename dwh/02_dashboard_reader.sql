BEGIN;

DO $$
BEGIN
    IF current_database() <> 'furniture_dwh' THEN
        RAISE EXCEPTION 'Connect to furniture_dwh before creating the dashboard role';
    END IF;

    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'furniture_dashboard') THEN
        RAISE EXCEPTION 'Role furniture_dashboard already exists. Verify its owner and permissions.';
    END IF;
END;
$$;

CREATE ROLE furniture_dashboard
    LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS
    CONNECTION LIMIT 8;

GRANT CONNECT ON DATABASE furniture_dwh TO furniture_dashboard;
GRANT USAGE ON SCHEMA dbt_dev_marts TO furniture_dashboard;

ALTER ROLE furniture_dashboard IN DATABASE furniture_dwh
    SET default_transaction_read_only = on;

ALTER ROLE furniture_dashboard IN DATABASE furniture_dwh
    SET statement_timeout = '15s';

COMMIT;
