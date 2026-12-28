import logging
import os
import re
from decimal import Decimal
from pathlib import Path

import psycopg2
from dotenv import load_dotenv

ROOT = Path(__file__).resolve().parents[2]
MODELS = ROOT / "dbt_project" / "models" / "intermediate"
LOG = logging.getLogger(__name__)


FIXTURES = """
with stg_orders(order_id, customer_id, order_status, is_cancelled, discount_rate, shipping_cost) as (
    values (1, 11, 'OPLACONE',    false, 0.100, 15.00),
           (2, 12, 'W_PRODUKCJI', false, 0.000,  0.00),
           (3, 13, 'ANULOWANE',   true,  0.000,  0.00),
           (4, 14, 'NOWE',        false, 0.100,  0.00),
           (5, 15, 'OPLACONE',    false, 0.000,  0.00),
           (6, 16, 'NOWE',        false, 0.000,  0.00)
),
stg_order_items(order_id, product_id, quantity, unit_price) as (
    values (1, 21, 2, 100.00), (1, 22, 1, 50.00), (2, 21, 1, 600.00),
           (3, 23, 1, 120.00), (4, 24, 1, 10.05), (4, 25, 1, 20.05),
           (5, 21, 1, 100.00), (6, 21, 1, 100.00)
),
stg_payment_methods(payment_method_id, is_deferred_payment) as (
    values (1, false), (2, true)
),
attempts(order_id, payment_method_id, amount, payment_status) as (
    values (1, 1, 240.00, 'ODRZUCONA'), (1, 1, 100.00, 'ZAKSIEGOWANA'),
           (1, 1, 140.00, 'ZAKSIEGOWANA'), (2, 2, 600.00, 'OCZEKUJACA'),
           (3, 2, 120.00, 'ZWROCONA'), (5, 1, 130.00, 'ZAKSIEGOWANA'),
           (6, 1, 40.00, 'ZAKSIEGOWANA')
),
stg_payments as (
    select a.*, payment_status = 'ZAKSIEGOWANA' as is_posted,
           payment_status = 'ODRZUCONA' as is_rejected
    from attempts a
),
job_data(production_order_id, order_id, product_id, production_status, planned_end_date, completion_date) as (
    values (101, 1,    21, 'ZAKONCZONE',  date '2026-03-10', date '2026-03-12'),
           (102, 1,    22, 'ZAKONCZONE',  date '2026-03-10', date '2026-03-09'),
           (103, 2,    21, 'W_TOKU',      date '2026-03-13', null),
           (104, null, 24, 'ZAKONCZONE',  date '2026-03-09', date '2026-03-09'),
           (105, null, 25, 'ZAKONCZONE',  date '2026-03-10', date '2026-03-11'),
           (106, 3,    23, 'ANULOWANE',   date '2026-03-12', null),
           (107, 5,    21, 'ZAKONCZONE',  null,              date '2026-03-12')
),
stg_production_orders as (
    select j.*, order_id is null as is_make_to_stock from job_data j
),
stg_production_calendar(production_date, available_labor_hours, has_capacity, notes) as (
    values (date '2026-03-09', 48.00, true,  null),
           (date '2026-03-10', 48.00, true,  null),
           (date '2026-03-11', 48.00, true,  null),
           (date '2026-03-14',  0.00, false, 'weekend'),
           (date '2026-03-16',  8.00, true,  'overload'),
           (date '2026-03-17', 24.00, true,  'missing job')
),
stg_production_plan(production_order_id, production_date, allocated_labor_hours) as (
    values (101, date '2026-03-09', 20.00), (104, date '2026-03-09', 16.00),
           (101, date '2026-03-10', 12.00), (103, date '2026-03-16', 10.00),
           (999, date '2026-03-17',  3.00)
)
"""
SOURCES = {
    "stg_orders", "stg_order_items", "stg_payments", "stg_payment_methods",
    "stg_production_calendar", "stg_production_orders", "stg_production_plan",
}
CASES = {
    "int_order_payments": (
        "order_id, item_line_count, payment_attempt_count, rejected_payment_count, "
        "order_total, posted_amount, refunded_amount, remaining_amount, outstanding_amount, "
        "has_deferred_payment, is_fully_paid",
        [
            (1, 2, 3, 1, 240, 240, 0, 0, 0, False, True),
            (2, 1, 1, 0, 600, 0, 0, 600, 600, True, False),
            (3, 1, 1, 0, 120, 0, 120, 120, 0, False, None),
            (4, 2, 0, 0, Decimal("27.09"), 0, 0, Decimal("27.09"), Decimal("27.09"), False, False),
            (5, 1, 1, 0, 100, 130, 0, -30, 0, False, True),
            (6, 1, 1, 0, 100, 40, 0, 60, 60, False, False),
        ],
    ),
    "int_production_delays": (
        "production_order_id, completion_variance_days, delay_days, is_delayed, "
        "order_evaluated_job_count, order_delayed_job_count, order_max_delay_days",
        [
            (101, 2, 2, True, 2, 1, 2),
            (102, -1, 0, False, 2, 1, 2),
            (103, None, None, None, 0, 0, None),
            (104, 0, 0, False, None, None, None),
            (105, 1, 1, True, None, None, None),
            (106, None, None, None, 0, 0, None),
            (107, None, None, None, 0, 0, None),
        ],
    ),
    "int_daily_capacity": (
        "to_char(production_date, 'YYYY-MM-DD'), order_labor_hours, stock_labor_hours, "
        "unmatched_labor_hours, allocated_labor_hours, free_labor_hours, "
        "capacity_utilization_pct, is_over_capacity",
        [
            ("2026-03-09", 20, 16, 0, 36, 12, 75, False),
            ("2026-03-10", 12, 0, 0, 12, 36, 25, False),
            ("2026-03-11", 0, 0, 0, 0, 48, 0, False),
            ("2026-03-14", 0, 0, 0, 0, 0, None, False),
            ("2026-03-16", 10, 0, 0, 10, -2, 125, True),
            ("2026-03-17", 0, 0, 3, 3, 21, Decimal("12.5"), False),
        ],
    ),
}


def render_query(model_name, columns):
    """Substitute only the simple ref() calls used by this exercise."""
    sql = (MODELS / f"{model_name}.sql").read_text(encoding="utf-8-sig").strip()
    for source in SOURCES:
        pattern = r"""\{\{\s*ref\(\s*['"]""" + source + r"""['"]\s*\)\s*\}\}"""
        sql = re.sub(pattern, source, sql)
    if "{{" in sql or "{%" in sql:
        raise ValueError(f"{model_name}: unrecognized Jinja expression")
    return f"{FIXTURES}select {columns} from (\n{sql.removesuffix(';')}\n) as result order by 1"


def check(cursor):
    passed = 0
    for model_name, (columns, expected) in CASES.items():
        cursor.execute(render_query(model_name, columns))
        actual = cursor.fetchall()
        if actual != expected:
            for index in range(max(len(actual), len(expected))):
                got = actual[index] if index < len(actual) else None
                wanted = expected[index] if index < len(expected) else None
                if got != wanted:
                    raise AssertionError(
                        f"{model_name} row {index + 1} ({columns})\nExpected {wanted!r}\nGot {got!r}"
                    )
        passed += len(actual)
        LOG.info("%s: PASS %d/%d", model_name, len(actual), len(expected))
    LOG.info("PASS %d/%d", passed, sum(len(rows) for _, rows in CASES.values()))


def main():
    logging.basicConfig(level=logging.INFO, format="%(message)s")
    load_dotenv(ROOT / ".env")
    conn = psycopg2.connect(
        host=os.environ["PG_HOST"], port=int(os.environ["PG_PORT"]),
        dbname=os.environ["PG_DB"], user=os.environ["PG_USER"],
        password=os.environ["PG_PASSWORD"], connect_timeout=10,
    )
    try:
        conn.set_session(readonly=True)
        with conn.cursor() as cursor:
            check(cursor)
    finally:
        conn.close()


if __name__ == "__main__":
    main()
