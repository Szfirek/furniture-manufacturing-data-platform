
import logging
import sys
from contextlib import closing
from datetime import date

from psycopg import sql

from ingestion import extract_load as elt


log = logging.getLogger(__name__)


def check(day: date) -> None:
    with closing(elt.get_mssql_connection()) as source, elt.get_postgres_connection() as pg:
        cur = source.cursor()
        if cur.execute("SELECT DB_NAME()").fetchone()[0] != "FurnitureSourceDB":
            raise RuntimeError("Unexpected source database")
        if pg.info.dbname != "furniture_dwh":
            raise RuntimeError("Unexpected warehouse database")

        row = cur.execute(
            "SELECT RunKind, RunId, RecordedAtUtc FROM dbo.SimulationDays WHERE BusinessDate = ?",
            day,
        ).fetchone()
        if row is None or row[0] != "DAILY":
            raise RuntimeError(f"No committed DAILY simulation for {day}")
        log.info("Day=%s run=%s recorded_utc=%s", day, row[1], row[2])

        def count(table: str, current=False) -> int:
            schema, name = table.split(".")
            query = sql.SQL("SELECT COUNT(*) FROM {}").format(sql.Identifier(schema, name))
            if current:
                query += sql.SQL(" WHERE dbt_valid_to IS NULL")
            return pg.execute(query).fetchone()[0]

        watermarks = dict(pg.execute(
            "SELECT table_name, last_sync_version FROM raw.etl_watermarks"
        ).fetchall())
        errors = []
        raw_counts = {}
        tracked = 0

        for table in elt.TABLES_CONFIG:
            name = table["source_table"]
            target = table["target_table"]
            # Only identifiers from the repository's static TABLES_CONFIG.
            source_count = cur.execute(f"SELECT COUNT_BIG(*) FROM dbo.[{name}]").fetchone()[0]
            raw_count = count("raw." + target)
            raw_counts[target] = raw_count
            if source_count != raw_count:
                errors.append(f"{name} source={source_count} raw={raw_count}")
            if name not in watermarks:
                errors.append(f"{name} missing watermark")
            elif table["strategy"] == "incremental":
                tracked += 1
                if watermarks[name] is None:
                    errors.append(f"{name} missing Change Tracking version")

        for table, raw in [
            ("dbt_dev_marts.fct_order_items", "pozycje_zamowienia"),
            ("dbt_dev_marts.fct_payments", "platnosci"),
            ("dbt_dev_marts.fct_production_orders", "zlecenia_produkcyjne"),
            ("dbt_dev_marts.fct_daily_capacity", "kalendarz_produkcji"),
            ("dbt_dev_snapshots.snp_products", "produkty"),
            ("dbt_dev_snapshots.snp_parts", "czesci"),
        ]:
            actual = count(table, current=".snp_" in table)
            if actual != raw_counts[raw]:
                errors.append(f"{table} count={actual} raw={raw_counts[raw]}")

        if errors:
            raise RuntimeError(" | ".join(errors))
        log.info("OK raw=%d tracked=%d facts=4 snapshots=2", len(raw_counts), tracked)

        totals = pg.execute(
            """
            SELECT count(DISTINCT order_id), count(*),
                   coalesce(sum(revenue_after_discount), 0)
            FROM dbt_dev_marts.fct_order_items WHERE ordered_at::date = %s
            """,
            (day,),
        ).fetchone()
        log.info("Day=%s orders=%s items=%s revenue=%s", day, *totals)


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(message)s")
    check(date.fromisoformat(sys.argv[1]))
