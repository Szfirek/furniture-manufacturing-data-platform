import argparse
import logging
import os
import subprocess
import sys
from datetime import date
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parents[1]
COMPOSE = ("docker", "compose", "--env-file", ".env.airflow")
SCHEDULER = "airflow-scheduler"
DBT_DIR = "/opt/airflow/dbt_project"
DBT = "/opt/airflow/venvs/dbt/bin/dbt"
ELT = "/opt/airflow/venvs/elt/bin/python"
LOG = logging.getLogger("furniture")
HELP = {
    "up": "Build and start Airflow and Streamlit",
    "down": "Stop the Compose stack and keep named volumes",
    "build": "Rebuild scheduler and dashboard images",
    "status": "Show all Compose services and their status",
    "logs": "Follow recent logs until Ctrl+C",
    "dashboard": "Rebuild and start only Streamlit on localhost:8501",
    "backfill-check": "Inspect SQL Server without generating data",
    "backfill": "Initialize a fresh source once, using 180 days by default",
    "elt": "Load source data, snapshot, transform and test without simulation",
    "snapshot": "Record current product and part versions",
    "dbt-run": "Build dbt models",
    "test": "Run the dbt test suite",
    "check-bi": "Check read-only dashboard access and report availability",
    "dbt-docs": "Generate dbt documentation and serve it locally until Ctrl+C",
}


def run(*arguments):
    LOG.info("Running %s", " ".join(arguments))
    subprocess.run(arguments, cwd=ROOT, check=True)


def compose(*arguments):
    run(*COMPOSE, *arguments)


def scheduler(*arguments):
    compose("exec", "-T", SCHEDULER, *arguments)


def dbt(*arguments):
    scheduler(DBT, *arguments, "--project-dir", DBT_DIR, "--profiles-dir", DBT_DIR)


def show_help():
    LOG.info("Furniture data platform")
    LOG.info("Usage  make TARGET  |  python scripts/project.py TARGET")
    for name, description in HELP.items():
        LOG.info("  make %-18s %s", name, description)
    LOG.info("Backfill options  HISTORY_DAYS=180 HISTORY_THROUGH=YYYY-MM-DD")
    LOG.info("Default final day  Yesterday in Europe/Warsaw")
    LOG.info("Documentation port  DOCS_PORT=8081")


def start_services(dashboard_only=False):
    compose("config", "--quiet")
    services = ("dashboard",) if dashboard_only else ()
    compose("up", "-d", "--build", "--wait", "--wait-timeout", "240", *services)
    if not dashboard_only:
        LOG.info("Airflow  http://localhost:8080")
    LOG.info("Dashboard  http://localhost:8501")


def backfill(check_only):
    args = [ELT, "/opt/airflow/generator/initial_backfill.py"]
    if check_only:
        args.append("--check")
    else:
        days = int(os.getenv("HISTORY_DAYS") or "180")
        if days < 1:
            raise ValueError("HISTORY_DAYS must be positive.")
        args.extend(("--days", str(days)))
        through = os.getenv("HISTORY_THROUGH", "").strip()
        if through:
            args.extend(("--through", date.fromisoformat(through).isoformat()))
    scheduler(*args)


def run_elt():
    scheduler(ELT, "-u", "/opt/airflow/ingestion/extract_load.py")
    dbt("snapshot")
    dbt("run")
    dbt("test")


def serve_docs():
    port = int(os.getenv("DOCS_PORT") or "8081")
    if not 1 <= port <= 65535:
        raise ValueError("DOCS_PORT must be between 1 and 65535.")
    with TemporaryDirectory(prefix="furniture-dbt-") as directory:
        handler = partial(SimpleHTTPRequestHandler, directory=directory)
        with ThreadingHTTPServer(("127.0.0.1", port), handler) as server:
            dbt("docs", "generate")
            for filename in ("index.html", "manifest.json", "catalog.json"):
                source = f"{SCHEDULER}:{DBT_DIR}/target/{filename}"
                compose("cp", source, str(Path(directory) / filename))
            LOG.info("dbt Docs  http://127.0.0.1:%s  |  Ctrl+C to stop", port)
            server.serve_forever()


def execute(target):
    if target == "help":
        show_help()
    elif target in ("up", "dashboard"):
        start_services(dashboard_only=target == "dashboard")
    elif target == "down":
        compose("down")
    elif target == "build":
        compose("build", SCHEDULER, "dashboard")
    elif target == "status":
        compose("ps", "-a")
    elif target == "logs":
        compose("logs", "--tail", "100", "--follow")
    elif target in ("backfill-check", "backfill"):
        backfill(check_only=target == "backfill-check")
    elif target == "elt":
        run_elt()
    elif target in ("snapshot", "dbt-run", "test"):
        dbt("run" if target == "dbt-run" else target)
    elif target == "check-bi":
        compose("exec", "-T", "dashboard", "python", "database.py")
    elif target == "dbt-docs":
        serve_docs()
    else:
        raise ValueError(f"Unknown task {target}")


def main():
    logging.basicConfig(level=logging.INFO, format="%(message)s", stream=sys.stdout)
    parser = argparse.ArgumentParser(description="Run local furniture platform tasks.")
    parser.add_argument("target", choices=["help", *HELP], nargs="?", default="help")
    args = parser.parse_args()
    try:
        execute(args.target)
    except FileNotFoundError as error:
        LOG.error("Missing executable or file: %s", error.filename)
        return 1
    except subprocess.CalledProcessError as error:
        LOG.error("Stopped at the failed step, exit code %s.", error.returncode)
        return error.returncode or 1
    except (OSError, ValueError) as error:
        LOG.error("%s", error)
        return 1
    except KeyboardInterrupt:
        return 0 if args.target in ("dbt-docs", "logs") else 130
    return 0


if __name__ == "__main__":
    sys.exit(main())
