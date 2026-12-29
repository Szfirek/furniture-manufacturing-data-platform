
import logging
from datetime import datetime, timedelta
from runpy import run_path
from types import SimpleNamespace


def main():
    namespace = run_path("/opt/airflow/dags/daily_furniture_elt_pipeline.py")
    dag = namespace["dag"]
    expected = [
        "simulate_business_day",
        "extract_load_mssql_to_postgres",
        "dbt_snapshot",
        "dbt_run",
        "dbt_test",
    ]
    assert dag.dag_id == "daily_furniture_elt_pipeline"
    assert not dag.catchup and dag.max_active_runs == 1
    assert dag.timetable.expression == "0 6 * * *"
    assert str(dag.timetable.timezone) == "Europe/Warsaw"
    assert not dag.timetable.run_immediately
    assert set(dag.task_dict) == set(expected)

    for index, name in enumerate(expected):
        task = dag.get_task(name)
        assert task.downstream_task_ids == set(expected[index + 1:index + 2]), name
        assert task.retries == 2, name
        assert task.retry_delay == timedelta(minutes=2), name
        assert task.on_retry_callback and task.on_failure_callback, name
        logging.info("OK task=%s", name)

    simulation = dag.get_task(expected[0])
    assert "--mode daily" in simulation.bash_command and simulation.append_env
    assert "--incremental-only" not in dag.get_task(expected[1]).bash_command
    template = dag.get_template_env().from_string(simulation.env["BUSINESS_DATE"])
    for stamp, override, target in [
        ("2026-01-15T23:30:00+00:00", None, "2026-01-16"),
        ("2026-07-15T22:30:00+00:00", None, "2026-07-16"),
        ("2026-07-15T22:30:00+00:00", "2026-07-10", "2026-07-10"),
    ]:
        value = template.render(
            params={"business_date": override},
            dag_run=SimpleNamespace(run_after=datetime.fromisoformat(stamp)),
        )
        assert value == target, (value, target)

    logging.info("DAG validation passed")


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(message)s", force=True)
    main()
