import logging
import os
import re
from datetime import date, timedelta
from pathlib import Path

import psycopg2
from dotenv import load_dotenv

ROOT = Path(__file__).resolve().parents[2]
MODELS = ROOT / "dbt_project" / "models" / "marts" / "dimensions"
LOG = logging.getLogger(__name__)

INPUTS = """
with stg_customers(customer_id, customer_type, first_name, last_name, company_name,
                   is_b2b_customer, registration_date) as (
    values (1, 'I', 'Anna', 'Testowa', null, false, date '2024-02-29'),
           (2, 'F', null, null, 'Biura Demo', true, date '2025-01-01'),
           (3, 'I', 'Jan', 'Przyklad', null, false, date '2025-02-01')
),
stg_addresses(address_id, customer_id, is_primary_address, city, country_code) as (
    values (11, 1, false, 'Berlin', 'DE'), (12, 1, true, 'Kraków', 'PL'),
           (31, 3, true, 'Opole', 'PL'), (32, 3, true, 'Poznań', 'PL')
),
stg_countries(country_code, country_name) as (
    values ('PL', 'Polska'), ('DE', 'Niemcy')
),
stg_payment_methods(payment_method_id, payment_method_name, is_deferred_payment) as (
    values (1, 'Karta', false), (2, 'Faktura 14 dni', true)
),
stg_categories(category_id, category_name) as (
    values (10, 'Biurka')
),
snp_products(dbt_scd_id, produkt_id, nazwa, opis, kategoria_id, cena_katalogowa,
             czas_montazu_rbh, aktywny, dbt_valid_from, dbt_valid_to) as (
    values ('v1', 42, 'Classic', null, 10, 599.00, 0.50, true,
            timestamp '2025-03-01 08:00:00', timestamp '2025-04-02 12:00:00'),
           ('v2', 42, 'Classic', null, 10, 649.00, 0.50, false,
            timestamp '2025-04-02 12:00:00', null),
           ('v3', 77, 'Wycofany', null, 99, 900.00, 0.75, true,
            timestamp '2025-05-01', timestamp '2025-06-01')
),
stg_orders(ordered_at, required_date, planned_date, shipped_date) as (
    values (timestamp '2025-03-10 09:00:00', date '2025-03-17', null::date, null::date)
),
stg_payments(created_at, posted_at) as (
    values (timestamp '2025-03-10 10:00:00', null::timestamp)
),
stg_production_orders(created_at, planned_start_date, planned_end_date, completion_date) as (
    values (timestamp '2025-03-10', date '2025-03-11', date '2025-03-15', null::date)
),
stg_production_plan(production_date) as (values (date '2025-03-12')),
stg_production_calendar(production_date) as (values (date '2026-01-02'))
"""
LOOKUP = """
select e.id, coalesce(p.product_key, '__UNKNOWN__') as product_key
from (values
    (1, 42, timestamp '2025-02-28 23:59:59'),
    (2, 42, timestamp '2025-03-01 08:00:00'),
    (3, 42, timestamp '2025-04-02 11:59:59'),
    (4, 42, timestamp '2025-04-02 12:00:00'),
    (5, 77, timestamp '2025-06-01 00:00:00')
) e(id, product_id, event_at)
left join model p
  on p.product_id = e.product_id
 and not p.is_unknown
 and p.valid_from <= e.event_at
 and (e.event_at < p.valid_to or p.valid_to is null)
order by e.id
"""


def query(name, select_sql):
    # This small demonstration only supports the simple ref() calls in these files.
    model = (MODELS / f"{name}.sql").read_text(encoding="utf-8-sig").strip()
    model = re.sub(r"""\{\{\s*ref\(\s*['"](\w+)['"]\s*\)\s*\}\}""", r"\1", model)
    if "{{" in model or "{%" in model:
        raise ValueError(f"{name}: unsupported Jinja, inspect the model")
    return f"{INPUTS}, model as (\n{model.removesuffix(';')}\n)\n{select_sql}"


def run(cur):
    passed = 0

    def verify(name, actual, expected):
        nonlocal passed
        if actual != expected:
            raise AssertionError(f"{name}: expected {expected!r}, got {actual!r}")
        LOG.info("PASS %s", name)
        passed += 1

    cur.execute(query("dim_date", """
        select date_key, calendar_date, calendar_year, quarter_number, month_number,
               day_of_month, iso_week_year, iso_week, iso_weekday, is_weekend,
               week_start_date, month_start_date, quarter_start_date, year_start_date
        from model order by calendar_date
    """))
    rows = cur.fetchall()
    start, stop = date(2024, 1, 1), date(2027, 1, 1)
    verify("calendar length", len(rows), (stop - start).days)
    for offset, row in enumerate(rows):
        day = start + timedelta(days=offset)
        quarter = (day.month - 1) // 3 + 1
        expected = (
            int(day.strftime("%Y%m%d")), day, day.year, quarter, day.month, day.day,
            *day.isocalendar(), day.weekday() >= 5, day - timedelta(days=day.weekday()),
            day.replace(day=1), date(day.year, 3 * quarter - 2, 1), date(day.year, 1, 1),
        )
        if row != expected:
            raise AssertionError(f"calendar {day}: expected {expected!r}, got {row!r}")
    LOG.info("PASS all %d days including leap year and ISO boundaries", len(rows))
    passed += 1

    cur.execute(query("dim_customers", """
        select customer_id, customer_name, is_b2b_customer, primary_address_count,
               primary_address_id, primary_city, primary_country_name
        from model order by customer_id
    """))
    verify("customers and primary addresses", cur.fetchall(), [
        (1, "Anna Testowa", False, 1, 12, "Kraków", "Polska"),
        (2, "Biura Demo", True, 0, None, None, None),
        (3, "Jan Przyklad", False, 2, None, None, None),
    ])

    cur.execute(query("dim_payment_methods", """
        select payment_method_id, payment_method_name, is_deferred_payment
        from model order by payment_method_id
    """))
    verify("methods including unused ones", cur.fetchall(), [(1, "Karta", False), (2, "Faktura 14 dni", True)])

    cur.execute(query("dim_products", """
        select product_key, product_id, category_name, catalog_price, is_active, is_current, is_unknown
        from model order by is_unknown desc, product_key
    """))
    verify("product history and unknown member", cur.fetchall(), [
        ("__UNKNOWN__", None, None, None, None, False, True),
        ("v1", 42, "Biurka", 599, True, False, False),
        ("v2", 42, "Biurka", 649, False, True, False),
        ("v3", 77, None, 900, True, False, False),
    ])

    cur.execute(query("dim_products", LOOKUP))
    verify("version boundaries and uncovered events", cur.fetchall(), [
        (1, "__UNKNOWN__"), (2, "v1"), (3, "v1"), (4, "v2"), (5, "__UNKNOWN__")
    ])
    LOG.info("PASS %d/6", passed)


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
        with conn.cursor() as cur:
            run(cur)
    finally:
        conn.close()


if __name__ == "__main__":
    main()
