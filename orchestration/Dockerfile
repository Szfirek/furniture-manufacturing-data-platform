# ============================================================
# BASE AIRFLOW IMAGE
# ============================================================

FROM apache/airflow:3.4.1

USER airflow

WORKDIR /opt/airflow


# ============================================================
# PYTHON ELT ENVIRONMENT
# ============================================================

COPY generator/requirements.txt /tmp/generator.txt
COPY ingestion/requirements.txt /tmp/ingestion.txt

RUN python -m venv /opt/airflow/venvs/elt \
    && /opt/airflow/venvs/elt/bin/python -m pip install --no-cache-dir \
       -r /tmp/generator.txt \
       -r /tmp/ingestion.txt \
    && /opt/airflow/venvs/elt/bin/python -m pip check


# ============================================================
# ELT DEPENDENCIES AND ODBC DRIVER VALIDATION
# ============================================================

RUN /opt/airflow/venvs/elt/bin/python -c \
    "import pyodbc, psycopg, faker, dotenv; assert 'ODBC Driver 18 for SQL Server' in pyodbc.drivers(), pyodbc.drivers()"


# ============================================================
# DBT ENVIRONMENT
# ============================================================

COPY dbt_project/requirements.txt /tmp/dbt.txt

RUN python -m venv /opt/airflow/venvs/dbt \
    && /opt/airflow/venvs/dbt/bin/python -m pip install --no-cache-dir \
       -r /tmp/dbt.txt \
    && /opt/airflow/venvs/dbt/bin/python -m pip check


# ============================================================
# DBT WORKING DIRECTORIES
# ============================================================

RUN mkdir -p /opt/airflow/dbt_project/target \
    && mkdir -p /opt/airflow/dbt_project/logs