from airflow.providers.standard.operators.bash import BashOperator
from airflow.sdk import DAG, Param


# ============================================================
# PROJECT PATHS
# ============================================================

ROOT = "/opt/airflow"

ELT_PYTHON = f"{ROOT}/venvs/elt/bin/python"

DBT = f"{ROOT}/venvs/dbt/bin/dbt"

DBT_DIR = f"{ROOT}/dbt_project"

DBT_ARGS = (
    f"--project-dir {DBT_DIR} "
    f"--profiles-dir {DBT_DIR}"
)


# ============================================================
# DAG CONFIGURATION
# ============================================================

with DAG(

    dag_id="daily_furniture_elt_pipeline",

    description=(
        "Simulate one business day, load raw data "
        "and validate the warehouse."
    ),

    schedule=None,

    catchup=False,

    max_active_runs=1,

    is_paused_upon_creation=True,

    tags=[
        "furniture",
        "elt",
        "dbt",
    ],

    default_args={

        "owner": "data_engineering",

        "retries": 0,

        "do_xcom_push": False,

        "skip_on_exit_code": None,

    },

    params={

        "business_date": Param(

            type="string",

            format="date",

            title="Business date",

            description=(
                "Date to simulate in SQL Server "
                "(YYYY-MM-DD)."
            ),

        ),

    },

) as dag:


    # ========================================================
    # TASK 1 - BUSINESS DAY SIMULATION
    # ========================================================

    simulate_business_day = BashOperator(

        task_id="simulate_business_day",

        cwd=ROOT,

        env={

            "BUSINESS_DATE": "{{ params.business_date }}",

        },

        append_env=True,

        bash_command=(

            f"exec {ELT_PYTHON} -u "

            f"{ROOT}/generator/simulate.py "

            '--mode daily --date "$BUSINESS_DATE"'

        ),

    )


    # ========================================================
    # TASK 2 - DATA EXTRACTION AND LOADING
    # ========================================================

    extract_load_mssql_to_postgres = BashOperator(

        task_id="extract_load_mssql_to_postgres",

        cwd=ROOT,

        bash_command=(

            f"exec {ELT_PYTHON} -u "

            f"{ROOT}/ingestion/extract_load.py"

        ),

    )


    # ========================================================
    # TASK 3 - DBT SNAPSHOTS
    # ========================================================

    dbt_snapshot = BashOperator(

        task_id="dbt_snapshot",

        cwd=DBT_DIR,

        bash_command=(

            f"exec {DBT} snapshot {DBT_ARGS}"

        ),

    )


    # ========================================================
    # TASK 4 - DBT TRANSFORMATIONS
    # ========================================================

    dbt_run = BashOperator(

        task_id="dbt_run",

        cwd=DBT_DIR,

        bash_command=(

            f"exec {DBT} run {DBT_ARGS}"

        ),

    )


    # ========================================================
    # TASK 5 - DBT DATA QUALITY TESTS
    # ========================================================

    dbt_test = BashOperator(

        task_id="dbt_test",

        cwd=DBT_DIR,

        bash_command=(

            f"exec {DBT} test {DBT_ARGS}"

        ),

    )


    # ========================================================
    # TASK DEPENDENCIES
    # ========================================================

    (
        simulate_business_day

        >> extract_load_mssql_to_postgres

        >> dbt_snapshot

        >> dbt_run

        >> dbt_test
    )