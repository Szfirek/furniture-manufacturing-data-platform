import logging
import os
from pathlib import Path

import psycopg2
from dotenv import load_dotenv

logger = logging.getLogger(__name__)
ROOT = Path(__file__).resolve().parents[2]
MODEL = ROOT / "dbt_project" / "models" / "intermediate" / "int_product_bom_costs.sql"

FIXTURE = """
with snp_products (
    produkt_id, dbt_scd_id, cena_katalogowa, czas_montazu_rbh, aktywny,
    dbt_valid_from, dbt_valid_to
) as (
    values
        (1, 'v1', 599.00, 0.50, true, timestamp '2026-03-01', timestamp '2026-06-02'),
        (1, 'v2', 649.00, 0.50, true, timestamp '2026-06-02', null)
),
snp_parts (czesc_id, typ_czesci_id, koszt_jednostkowy, dbt_valid_from, dbt_valid_to) as (
    values
        (1, 1, 110.00, timestamp '2026-03-01', timestamp '2026-04-02'),
        (1, 1, 121.00, timestamp '2026-04-02', timestamp '2026-05-01'),
        (1, 1, 121.00, timestamp '2026-05-02', null),
        (2, 2, 115.00, timestamp '2026-03-01', null),
        (3, 2,  15.00, timestamp '2026-03-01', null),
        (4, 3,   0.35, timestamp '2026-03-01', null),
        (5, 3,   0.90, timestamp '2026-03-01', null),
        (6, 3,   3.00, timestamp '2026-03-01', null)
),
stg_product_bom (product_id, part_id, quantity_per_product) as (
    values (1, 1, 1), (1, 2, 1), (1, 3, 1), (1, 4, 12), (1, 5, 8), (1, 6, 1)
),
stg_part_types (part_type_id, labor_hours_per_unit) as (
    values (1, 0.150), (2, 0.100), (3, 0.005)
),
stg_settings (setting_id, labor_hour_rate) as (
    values (1, 60.00)
)
select valid_from, valid_to, product_version_id, is_cost_complete,
       covered_part_count, unit_manufacturing_cost, catalog_margin
from (
"""
SOURCES = ("snp_products", "snp_parts", "stg_product_bom", "stg_part_types", "stg_settings")
EXPECTED = [
    ("2026-03-01", "2026-04-02", "v1", True, 6, "311.70", "287.30"),
    ("2026-04-02", "2026-05-01", "v1", True, 6, "322.70", "276.30"),
    ("2026-05-01", "2026-05-02", "v1", False, 5, None, None),
    ("2026-05-02", "2026-06-02", "v1", True, 6, "322.70", "276.30"),
    ("2026-06-02", None, "v2", True, 6, "322.70", "326.30"),
]


def query():

    model = MODEL.read_text(encoding="utf-8-sig")
    for name in SOURCES:
        model = model.replace("{{ ref('" + name + "') }}", name)
    if "{{" in model or "{%" in model:
        raise ValueError("Unexpected Jinja in model. Check the five ref() calls.")
    return FIXTURE + model.rstrip().removesuffix(";") + "\n) as demo order by valid_from"


def validate(rows):
    actual = [
        (start.date().isoformat(), end.date().isoformat() if end else None, version,
         complete, covered, f"{cost:.2f}" if cost is not None else None,
         f"{margin:.2f}" if margin is not None else None)
        for start, end, version, complete, covered, cost, margin in rows
    ]
    for row in actual:
        logger.info("%s", " | ".join(map(str, row)))
    if actual != EXPECTED:
        raise AssertionError(f"Unexpected cost history. Expected {EXPECTED!r}")
    logger.info("PASS 5/5")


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
            cur.execute(query())
            validate(cur.fetchall())
    finally:
        conn.close()


if __name__ == "__main__":
    main()
