CREATE SCHEMA IF NOT EXISTS raw;

CREATE TABLE IF NOT EXISTS raw.etl_watermarks (
    table_name        TEXT PRIMARY KEY,
    last_sync_version BIGINT,
    last_run_at       TIMESTAMP NOT NULL,
    rows_upserted     INTEGER NOT NULL DEFAULT 0,
    rows_deleted      INTEGER NOT NULL DEFAULT 0
);