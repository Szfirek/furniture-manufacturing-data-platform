# Furniture Manufacturing Data Platform (OLTP → DWH)

![MS SQL Server](https://img.shields.io/badge/Source_OLTP-MS_SQL_Server-CC2927?style=flat&logo=microsoftsqlserver&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/DWH-PostgreSQL-336791?style=flat&logo=postgresql&logoColor=white)
![Python](https://img.shields.io/badge/Ingestion_%26_Sim-Python_3.10+-3776AB?style=flat&logo=python&logoColor=white)
![Status](https://img.shields.io/badge/Status-Stage_2_Complete-2EA44F?style=flat)

End-to-end **Data Engineering** portfolio project transforming a realistic **MS SQL Server transactional ERP/e-commerce database (OLTP)** for a computer-room furniture manufacturer into an **analytical Data Warehouse (OLAP)** in **PostgreSQL**.

---

## Project Overview

Rather than relying on static CSV datasets, this project starts from a fully normalized (3NF) operational database supporting an online manufacturer of computer-room furniture (chairs, office & gaming desks, conference tables, ergonomic armchairs, mobile projector stands, and interactive boards).

The business operates in a **hybrid Make-to-Stock / Make-to-Order** model with finite daily factory capacity (labor hours / Rbh). Running heavy historical reporting directly on the OLTP server risks lock contention with transactional order scheduling (`sp_getapplock`). The goal of this platform is to decouple analytics from operations by building a reliable, incremental **ELT pipeline**, a dimensional **Star Schema**, historical price tracking (**SCD Type 2**), automated data quality checks, and executive BI dashboards.

---

## Architecture

```mermaid
flowchart LR
    subgraph S1["Stage 1: OLTP Source & Simulation (Done)"]
        SIM["Python Simulator<br/>Faker + pyodbc"] -->|Stored Procedures| MSSQL[("MS SQL Server<br/>17 Tables · 3NF<br/>Change Tracking ON")]
    end

    subgraph S2["Stage 2: Incremental EL & Raw Layer (Done)"]
        EL["Python EL Pipeline<br/>pyodbc + psycopg"] -->|Full Load: 8 tbl<br/>Change Tracking: 9 tbl| RAW[("PostgreSQL DWH<br/>raw schema<br/>+ etl_watermarks")]
        MSSQL -.->|CHANGETABLE I/U/D| EL
    end

    subgraph S3["Stage 3–4: Transformations, Orchestration & BI (Planned)"]
        RAW --> DBT["dbt Core<br/>Staging → Star Schema<br/>SCD2 + Data Tests"]
        DBT --> MARTS[("PostgreSQL DWH<br/>marts schema")]
        MARTS --> BI["BI Dashboard<br/>Metabase / Streamlit"]
        AF["Apache Airflow<br/>Daily DAG"] -.-> SIM & EL & DBT
    end
```

---

## Tech Stack

| Layer | Technology | Status | Role |
| :--- | :--- | :---: | :--- |
| **Source System (OLTP)** | MS SQL Server (T-SQL) | Done | 3NF ERP database: sales, BOM, inventory, capacity scheduling |
| **Data Simulation** | Python (`pyodbc`, `Faker`, `python-dotenv`) | Done | Day-by-day business traffic, seasonality, price changes |
| **Change Detection** | SQL Server Change Tracking | Done | Native tracking of `INSERT`, `UPDATE`, and `DELETE` deltas |
| **Extract & Load (EL)** | Python (`pyodbc`, `psycopg` v3) | Done | Idempotent full & incremental ingestion with watermarks |
| **Data Warehouse (DWH)** | PostgreSQL | Done | Landing zone (`raw` schema) and future analytical layers |
| **Transformations & DQ** | dbt Core (`dbt-postgres`) | Planned | Dimensional modeling (Star Schema), SCD Type 2, tests |
| **Orchestration** | Apache Airflow | Planned | Automated daily pipeline scheduling & alerting |
| **BI & Visualization** | Metabase / Streamlit | Planned | Margin analysis, capacity bottlenecks, OTIF metrics |

---

## Repository Structure

```text
.
├── docs/
│   └── erd_source.png                  # Source OLTP Entity-Relationship Diagram (17 tables)
├── source_db/                          # Stage 1: MS SQL Server OLTP database
│   ├── 01_tables.sql                   # 17 normalized tables with constraints & computed columns
│   ├── 02_views.sql                    # Analytical & operational views + ufn_Okresy
│   ├── 03_procedures.sql               # Business logic procedures (order allocation, MRP, payments)
│   ├── 04_triggers.sql                 # Capacity limits, status transitions, active product checks
│   ├── 05_tests.sql                    # 22 automated transactional test cases (rollback-safe)
│   ├── 06_seed.sql                     # Idempotent catalog, BOM (20 products, 32 parts) & calendar
│   └── 07_enable_change_tracking.sql   # Enables native Change Tracking on 9 incremental tables
├── generator/                          # Stage 1: Business traffic simulator
│   ├── requirements.txt
│   └── simulate.py                     # Day-by-day simulation calling OLTP stored procedures
├── dwh/                                # Stage 2: PostgreSQL Data Warehouse setup
│   └── 01_create_raw_tables.sql        # raw schema, 17 mirror tables, raw.etl_watermarks
├── ingestion/                          # Stage 2: Extract & Load pipeline
│   └── extract_load.py                 # Full & incremental (Change Tracking) ingestion script
├── .env.example                        # Environment variables template
└── README.md
```

---

## Completed Stages

### Stage 1: Operational Database (OLTP) & Business Simulator

The source system is a 17-table MS SQL Server database organized into four business domains:
* **Catalog & BOM (`Ustawienia`, `Kategorie`, `Produkty`, `TypyCzesci`, `Czesci`, `SkladProduktu`)**: multi-part recipes calculating unit material cost, labor hours (Rbh), and manufacturing cost.
* **Inventory (`MagazynProduktow`)**: physical stock, reservations, computed available quantity, and minimum safety stock.
* **Sales & Payments (`Kraje`, `Klienci`, `Adresy`, `Zamowienia`, `PozycjeZamowienia`, `MetodyPlatnosci`, `Platnosci`)**: B2C and B2B customers, multiple payment attempts, deferred invoicing, and order-level discounts.
* **Production Planning (`KalendarzProdukcji`, `ZleceniaProdukcyjne`, `PlanProdukcji`)**: finite-capacity daily scheduling with Make-to-Stock vs. Make-to-Order allocation logic.

**Key highlights:**
* **Verified business logic:** 22 automated T-SQL test cases (`05_tests.sql`) validating distant/standard/urgent/unfeasible deadlines, stock reservations, cancellations, deferred payments, demand-based restocking, and all 7 trigger guardrails—executed inside rollback transactions.
* **Idempotent seeding:** `06_seed.sql` populates 6 categories, 20 furniture products, 32 parts, full BOM recipes, initial inventory levels, and a 1.5-year production calendar (48 Rbh/day).
* **Historical simulation:** A Python simulator (`generator/simulate.py`) generates multi-month operational history day by day through stored procedures (using an optional `@DataSymulacji` parameter), including seasonal B2B demand spikes, rejected payments, order cancellations, and quarterly part/product price updates.

> *Tip: Place your source ERD diagram at `docs/erd_source.png` and uncomment the line below:*
> `<!-- ![Source ERD](docs/erd_source.png) -->`

---

### Stage 2: Incremental Extract & Load Pipeline (MS SQL → PostgreSQL)

To move data from OLTP to the PostgreSQL Data Warehouse (`furniture_dwh`, `raw` schema) without full daily reloads or missed status updates, the ingestion layer implements a **hybrid Full + Incremental strategy** powered by **SQL Server Change Tracking**.

**Ingestion Strategy (17 tables):**
* **Full Load (8 small reference/state tables):** `Ustawienia`, `Kraje`, `Kategorie`, `TypyCzesci`, `MetodyPlatnosci`, `SkladProduktu`, `MagazynProduktow`, `KalendarzProdukcji` — loaded via transactional `TRUNCATE` + bulk `INSERT`.
* **Incremental Load via Change Tracking (9 transactional & pricing tables):** `Klienci`, `Adresy`, `Zamowienia`, `PozycjeZamowienia`, `Platnosci`, `ZleceniaProdukcyjne`, `PlanProdukcji`, `Produkty`, `Czesci` — deltas extracted via `CHANGETABLE(CHANGES ..., @last_sync_version) LEFT JOIN`.

**Data Engineering best practices implemented:**
* **Native `INSERT`, `UPDATE`, and `DELETE` capture:** Using `LEFT JOIN` with `CHANGETABLE` ensures hard deletes in `PlanProdukcji` (triggered when orders are cancelled or finished early) are accurately propagated to PostgreSQL.
* **Idempotency & Watermarking:** Target tables enforce primary keys (including composite PKs on `pozycje_zamowienia` and `plan_produkcji`) and use PostgreSQL `INSERT ... ON CONFLICT DO UPDATE` (UPSERT). Sync versions and row counts are persisted atomically in `raw.etl_watermarks`.
* **Automatic fallback:** If a table is loaded for the first time or its retention window expires (`last_sync_version < CHANGE_TRACKING_MIN_VALID_VERSION`), the pipeline automatically performs a safe full resync.
* **Ingestion metadata:** Every table in `raw` includes a `_loaded_at` timestamp, while foreign keys and check constraints are intentionally omitted in `raw` to decouple ingestion from downstream data quality validation.

---

## Architectural Decisions

1. **Why SQL Server Change Tracking over `UpdatedAt` triggers?**
   * Zero schema modifications to the source OLTP tables.
   * Captures `DELETE` operations natively (essential for `PlanProdukcji`), which timestamp-based watermarking cannot detect.
2. **Why decouple analytics from MS SQL Server views?**
   * Transactional order placement uses `sp_getapplock` for capacity scheduling; offloading analytical queries to PostgreSQL prevents reporting workloads from blocking operational transactions.

---

## Quick Start

### Prerequisites
* Local **MS SQL Server** instance + ODBC Driver 17/18 for SQL Server
* Local **PostgreSQL** instance
* **Python 3.10+**

### Setup
1. **Clone the repository and configure environment variables:**
   ```bash
   cp .env.example .env
   # Fill in your local MS SQL Server and PostgreSQL connection details in .env
   ```
2. **Initialize the OLTP source database (MS SQL Server):**
   Create a database (e.g., `FurnitureSourceDB`) and run the scripts in `source_db/` in numerical order (`01` through `07`).
3. **Initialize the Data Warehouse landing zone (PostgreSQL):**
   Create a database (`furniture_dwh`) and run `dwh/01_create_raw_tables.sql`.
4. **Install Python dependencies and run the pipeline:**
   ```bash
   python -m venv .venv
   # Activate venv, then:
   pip install -r generator/requirements.txt

   # 1. Simulate business history in MS SQL Server
   python generator/simulate.py

   # 2. Extract & Load into PostgreSQL raw schema
   python ingestion/extract_load.py
   ```

---

## Roadmap (Upcoming Stages)

- [ ] **Stage 3 — Transformations & Data Quality (dbt Core):**
  - Staging layer (`stg_*`), dimensional Star Schema (`fct_order_items`, `fct_production_orders`, `fct_daily_capacity`, `fct_payments`, `dim_customers`, `dim_products`, `dim_date`).
  - **SCD Type 2** snapshots (`dbt snapshot`) tracking historical part & product price changes.
  - Built-in schema tests and custom singular business tests.
- [ ] **Stage 4 — Orchestration, BI & CI:**
  - Daily **Apache Airflow** DAG (`simulate` → `extract_load` → `dbt snapshot` → `dbt run` → `dbt test`).
  - Executive dashboard in **Metabase / Streamlit** (margin erosion, capacity bottlenecks > 80%, OTIF).
  - GitHub Actions CI (`ruff` + `dbt parse`).