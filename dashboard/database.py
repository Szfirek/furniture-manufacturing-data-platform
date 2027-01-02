import logging
import os
import sys
from contextlib import contextmanager

from sqlalchemy import URL, create_engine, select, table, text
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.pool import NullPool

REPORTS = (
    "rpt_product_catalog",
    "rpt_order_items",
    "rpt_sales_daily",
    "rpt_sales_monthly",
    "rpt_shipments",
    "rpt_shipments_monthly",
    "rpt_capacity_daily",
    "rpt_product_cost_history",
    "rpt_order_production_costs",
)

ACCESS_SQL = """
    select n.nspname as schema_name, c.relname as table_name,
           has_table_privilege(c.oid, 'SELECT') as can_select,
           has_any_column_privilege(c.oid, 'SELECT') as can_read_columns,
           has_table_privilege(c.oid, 'INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER')
             or has_any_column_privilege(c.oid, 'INSERT, UPDATE, REFERENCES') as can_modify
    from pg_catalog.pg_class c
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
    where n.nspname in ('raw', 'dbt_dev_staging', 'dbt_dev_intermediate',
                        'dbt_dev_snapshots', 'dbt_dev_marts')
      and c.relkind in ('r', 'p', 'v', 'm', 'f')
      and has_schema_privilege(n.oid, 'USAGE')
"""


class DashboardError(RuntimeError):
    pass


def database_url():
    keys = ("PG_HOST", "PG_PORT", "PG_DB", "PG_USER", "PG_PASSWORD")
    missing = [key for key in keys if not os.getenv(key)]
    if missing:
        raise DashboardError("Missing .env.dashboard settings: " + ", ".join(missing))
    if os.environ["PG_USER"] != "furniture_dashboard" or os.environ["PG_DB"] != "furniture_dwh":
        raise DashboardError("Use furniture_dashboard on furniture_dwh.")
    try:
        port = int(os.environ["PG_PORT"])
        if not 1 <= port <= 65535:
            raise ValueError
    except ValueError:
        raise DashboardError("Invalid PG_PORT in .env.dashboard.") from None
    return URL.create(
        "postgresql+psycopg",
        username=os.environ["PG_USER"],
        password=os.environ["PG_PASSWORD"],
        host=os.environ["PG_HOST"],
        port=port,
        database=os.environ["PG_DB"],
    )


@contextmanager
def connection():
    engine = create_engine(
        database_url(),
        poolclass=NullPool,
        connect_args={"connect_timeout": 5, "application_name": "furniture_dashboard"},
    )
    try:
        with engine.connect() as conn:
            yield conn
    except SQLAlchemyError as exc:
        code = getattr(getattr(exc, "orig", None), "sqlstate", None)
        message = {
            "28P01": "Authentication failed. Check the dashboard password.",
            "42501": "Permission denied. Check schema access and dbt grants.",
            "42P01": "A report is missing. Run the reporting models.",
            "57014": "The database query timed out. Retry after the dbt run.",
        }.get(code, "Check PostgreSQL, the connection settings and the dashboard password.")
        raise DashboardError(message) from None
    finally:
        engine.dispose()


def check_access(conn):
    session = conn.execute(text("""
        select current_user as login, current_database() as db,
               current_setting('transaction_read_only') as read_only,
               has_schema_privilege('dbt_dev_marts', 'CREATE') as can_create
    """)).mappings().one()
    if session["login"] != "furniture_dashboard" or session["db"] != "furniture_dwh":
        raise DashboardError("Unexpected database or user.")
    if session["read_only"] != "on" or session["can_create"]:
        raise DashboardError("Check the role's read-only settings and schema privileges.")
    readable = set()
    for row in conn.execute(text(ACCESS_SQL)).mappings():
        name = row["table_name"]
        expected = row["schema_name"] == "dbt_dev_marts" and name in REPORTS
        if row["can_modify"] or (not expected and (row["can_select"] or row["can_read_columns"])):
            raise DashboardError("Unexpected privileges on a warehouse relation. Review grants.")
        if expected and row["can_select"]:
            readable.add(name)
    missing = sorted(set(REPORTS) - readable)
    if missing:
        raise DashboardError("Missing reports or SELECT grants: " + ", ".join(missing))


def inspect_reports():
    with connection() as conn:
        check_access(conn)
        rows = []
        for name in REPORTS:
            report = table(name, schema="dbt_dev_marts")
            populated = conn.scalar(select(select(1).select_from(report).exists()))
            rows.append({"Report": name, "Data": "Available" if populated else "Empty"})
        return rows


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(message)s")
    try:
        reports = inspect_reports()
    except DashboardError as error:
        sys.exit(str(error))
    logging.info(
        "PASS | furniture_dwh | furniture_dashboard | read-only | %d/%d reports",
        len(reports),
        len(REPORTS),
    )
    for report in reports:
        logging.info("%s %s", report["Report"], report["Data"])
