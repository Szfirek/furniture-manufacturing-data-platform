import argparse
import logging
import subprocess
import sys
from contextlib import closing
from datetime import date, datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

import pyodbc
from simulate import CONN_STR

LOG = logging.getLogger("initial_backfill")
LOCK = """
SET NOCOUNT ON;
DECLARE @result int;
EXEC @result = sys.sp_getapplock
    @Resource = N'FurnitureSourceDB.InitialBackfill',
    @LockMode = 'Exclusive',
    @LockOwner = 'Session',
    @LockTimeout = 0;
SELECT @result;
"""
STATE = """
SELECT
    CASE WHEN EXISTS (SELECT 1 FROM dbo.Klienci) THEN 1 ELSE 0 END,
    CASE WHEN EXISTS (SELECT 1 FROM dbo.Zamowienia) THEN 1 ELSE 0 END,
    CASE WHEN EXISTS (SELECT 1 FROM dbo.ZleceniaProdukcyjne) THEN 1 ELSE 0 END,
    CASE WHEN OBJECT_ID(N'dbo.SimulationDays', N'U') IS NULL THEN 0 ELSE 1 END;
"""


def blockers(cursor):
    clients, orders, production, registry = cursor.execute(STATE).fetchone()
    found = []
    if clients:
        found.append("Klienci")
    if orders:
        found.append("Zamowienia")
    if production:
        found.append("ZleceniaProdukcyjne")
    if registry:
        record = cursor.execute("SELECT TOP (1) BusinessDate FROM dbo.SimulationDays").fetchone()
        if record:
            found.append("SimulationDays")
    return found


def initialize(connection, check, days, through):
    with closing(connection.cursor()) as cursor:
        if cursor.execute("SELECT DB_NAME()").fetchone()[0] != "FurnitureSourceDB":
            raise RuntimeError("Unexpected SQL Server database.")
        if not check and cursor.execute(LOCK).fetchone()[0] < 0:
            raise RuntimeError("Another initialization is running or the lock is unavailable.")
        found = blockers(cursor)
        if found:
            LOG.info("BACKFILL BLOCKED | Existing records in %s", ", ".join(found))
            if check:
                return
            raise RuntimeError("No data generated. Use make elt to refresh the warehouse.")
        if check:
            LOG.info("BACKFILL AVAILABLE | No previous business activity detected.")
            return
        start = through - timedelta(days=days - 1)
        LOG.info("Initial simulation from %s through %s (%s days)", start, through, days)
        subprocess.run(
            [
                sys.executable, "-u", str(Path(__file__).with_name("simulate.py")),
                "--mode", "backfill", "--days", str(days - 1), "--date", through.isoformat(),
            ],
            check=True,
        )
        LOG.info(
            "Simulation finished. Set @HistoryThrough to '%s' in source_db/08_simulation_days.sql.",
            through.strftime("%Y%m%d"),
        )


def main():
    logging.basicConfig(level=logging.INFO, format="%(message)s")
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--days", type=int, default=180)
    parser.add_argument("--through", type=date.fromisoformat)
    args = parser.parse_args()
    if args.days < 1:
        parser.error("--days must be positive")
    through = args.through or datetime.now(ZoneInfo("Europe/Warsaw")).date() - timedelta(days=1)
    pyodbc.pooling = False
    try:
        with closing(pyodbc.connect(CONN_STR, autocommit=True, timeout=15)) as conn:
            initialize(conn, args.check, args.days, through)
    except pyodbc.Error as error:
        state = error.args[0] if error.args else "unknown"
        LOG.error("SQL Server check failed. SQLSTATE %s", state)
        return 1
    except (RuntimeError, OverflowError) as error:
        LOG.error("%s", error)
        return 1
    except subprocess.CalledProcessError as error:
        LOG.error("Simulation failed. Check the source for partial data before retrying.")
        return error.returncode or 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
