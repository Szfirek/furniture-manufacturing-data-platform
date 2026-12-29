import logging
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

from airflow.providers.standard.operators.bash import BashOperator
from airflow.sdk import DAG, CronTriggerTimetable, Param


ROOT = "/opt/airflow"
ELT_PYTHON = f"{ROOT}/venvs/elt/bin/python"
DBT = f"{ROOT}/venvs/dbt/bin/dbt"
DBT_DIR = f"{ROOT}/dbt_project"
DBT_ARGS = f"--project-dir {DBT_DIR} --profiles-dir {DBT_DIR}"
TIMEZONE = "Europe/Warsaw"
log = logging.getLogger(__name__)


def warsaw_date(run_after: datetime) -> str:
    """Use one stable date for all attempts of the same DagRun."""
    return run_after.astimezone(ZoneInfo(TIMEZONE)).date().isoformat()


def log_event(context, level: int, event: str) -> None:
    ti = context["ti"]
    day = context["params"].get("business_date") or warsaw_date(
        context["dag_run"].run_after
    )
    log.log(
        level,
        "%s dag=%s task=%s run=%s business_date=%s attempt=%s",
        event, ti.dag_id, ti.task_id, ti.run_id, day, ti.try_number,
    )


def log_retry(context) -> None:
    log_event(context, logging.WARNING, "PIPELINE_RETRY")


def log_failure(context) -> None:
    log_event(context, logging.ERROR, "PIPELINE_ALERT")


with DAG(
    dag_id="daily_furniture_elt_pipeline",
    description="Simulate one day, load raw data and validate the warehouse.",
    schedule=CronTriggerTimetable(
        "0 6 * * *", timezone=TIMEZONE, run_immediately=False
    ),
    catchup=False,
    max_active_runs=1,
    is_paused_upon_creation=True,
    tags=["furniture", "elt", "dbt"],
    user_defined_macros={"warsaw_date": warsaw_date},
    default_args={
        "owner": "data_engineering",
        "retries": 2,
        "retry_delay": timedelta(minutes=2),
        "on_retry_callback": log_retry,
        "on_failure_callback": log_failure,
        "do_xcom_push": False,
        "skip_on_exit_code": None,
    },
    params={
        "business_date": Param(
            default=None,
            type=["null", "string"],
            format="date",
            title="Business date",
            description="Leave empty for the run date in Warsaw, or use YYYY-MM-DD.",
        ),
    },
) as dag:
    simulate_business_day = BashOperator(
        task_id="simulate_business_day",
        cwd=ROOT,
        env={
            "BUSINESS_DATE": "{{ params.business_date or warsaw_date(dag_run.run_after) }}",
            "SIMULATION_RUN_ID": "{{ run_id }}",
        },
        append_env=True,
        bash_command=(
            f"exec {ELT_PYTHON} -u {ROOT}/generator/simulate.py "
            '--mode daily --date "$BUSINESS_DATE"'
        ),
    )

    # The importer chooses FULL or incremental loading per table.
    extract_load_mssql_to_postgres = BashOperator(
        task_id="extract_load_mssql_to_postgres",
        cwd=ROOT,
        bash_command=f"exec {ELT_PYTHON} -u {ROOT}/ingestion/extract_load.py",
    )

    dbt_snapshot = BashOperator(
        task_id="dbt_snapshot",
        cwd=DBT_DIR,
        bash_command=f"exec {DBT} snapshot {DBT_ARGS}",
    )

    dbt_run = BashOperator(
        task_id="dbt_run",
        cwd=DBT_DIR,
        bash_command=f"exec {DBT} run {DBT_ARGS}",
    )

    dbt_test = BashOperator(
        task_id="dbt_test",
        cwd=DBT_DIR,
        bash_command=f"exec {DBT} test {DBT_ARGS}",
    )

    (
        simulate_business_day
        >> extract_load_mssql_to_postgres
        >> dbt_snapshot
        >> dbt_run
        >> dbt_test
    )
