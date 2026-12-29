# Furniture Manufacturing Data Platform

![SQL Server](https://img.shields.io/badge/MS_SQL_Server-OLTP-CC2927?style=flat&logo=microsoftsqlserver&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-DWH-336791?style=flat&logo=postgresql&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.10%2B-3776AB?style=flat&logo=python&logoColor=white)
![dbt](https://img.shields.io/badge/dbt-Core-FF694B?style=flat&logo=dbt&logoColor=white)
![Airflow](https://img.shields.io/badge/Apache_Airflow-3.4.1-017CEE?style=flat&logo=apacheairflow&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?style=flat&logo=docker&logoColor=white)

![Status](https://img.shields.io/badge/Project_Status-Stage_3_Complete-2EA44F?style=flat)
![Models](https://img.shields.io/badge/dbt_Models-29-FF694B?style=flat)
![Tests](https://img.shields.io/badge/dbt_Tests-252-8A2BE2?style=flat)
![Snapshots](https://img.shields.io/badge/SCD_Type_2-Snapshots-0078D4?style=flat)

An end-to-end **Data Engineering portfolio project** that simulates the operations of a furniture manufacturing company and transforms transactional data into an analytical data warehouse.

The platform combines a relational source system, incremental data ingestion, dimensional modeling, historical change tracking, automated data quality testing and daily workflow orchestration.

---

## Project at a Glance

| Metric | Implementation |
|---|---:|
| Source business tables | 17 |
| Incrementally loaded tables | 9 |
| Fully refreshed tables | 8 |
| dbt models | 29 |
| Staging views | 17 |
| Intermediate models | 4 |
| Dimension tables | 4 |
| Fact tables | 4 |
| SCD Type 2 snapshots | 2 |
| Generic dbt tests | 235 |
| Singular business tests | 4 |
| dbt unit tests | 13 |
| Total dbt test definitions | 252 |
| T-SQL business test cases | 22 |
| Airflow DAGs | 1 |
| Airflow tasks | 5 |
| Pipeline frequency | Daily at 06:00 Europe/Warsaw |

---

## Table of Contents

- [Business Context](#business-context)
- [Architecture](#architecture)
- [Technology Stack](#technology-stack)
- [Repository Structure](#repository-structure)
- [Stage 1 — Operational Database and Simulation](#stage-1--operational-database-and-simulation)
- [Stage 2 — Incremental Data Ingestion](#stage-2--incremental-data-ingestion)
- [Stage 3 — Transformations, Testing and Orchestration](#stage-3--transformations-testing-and-orchestration)
- [Dimensional Data Model](#dimensional-data-model)
- [Data Quality](#data-quality)
- [Workflow Orchestration](#workflow-orchestration)
- [Reliability and Error Handling](#reliability-and-error-handling)
- [Example Analytical Queries](#example-analytical-queries)
- [Architectural Decisions](#architectural-decisions)
- [Getting Started](#getting-started)
- [Roadmap](#roadmap)

---

## Business Context

The project models an online manufacturer of furniture and equipment for computer rooms, offices and educational facilities.

The product catalog includes office desks, gaming desks, conference tables, ergonomic chairs, mobile projector stands and interactive boards.

The company operates under a hybrid manufacturing strategy combining:

- **Make-to-Stock (MTS)** — production based on inventory levels and anticipated demand.
- **Make-to-Order (MTO)** — production triggered by customer orders.

Manufacturing capacity is limited by the number of labor hours available each day.

The operational system manages customer orders, product availability, production scheduling, inventory reservations, payments and deliveries.

The analytical platform is designed to answer business questions such as:

- Which product categories generate the highest revenue?
- How do changes in component prices affect manufacturing costs?
- Which products experience declining catalog margins?
- How frequently does production capacity exceed 80% utilization?
- What percentage of orders are shipped on time?
- How much demand is fulfilled from inventory versus new production?
- Which payment methods experience the highest rejection rates?
- How frequently are production orders completed behind schedule?

All operational data is synthetically generated using Python and SQL Server stored procedures.

---

## Architecture

```mermaid
flowchart TD

    subgraph ORCH["Orchestration"]
        AF["Apache Airflow"]
    end

    subgraph SOURCE["Operational System"]
        SIM["Python Business Simulator"]
        SQL[("SQL Server OLTP")]
        CT["Change Tracking"]

        SIM --> SQL
        SQL --> CT
    end

    subgraph INGEST["Extract and Load"]
        EL["Python Ingestion"]
        WM[("ETL Watermarks")]

        EL <--> WM
    end

    subgraph DWH["PostgreSQL Data Warehouse"]

        RAW[("Raw Layer")]

        STG["Staging - 17 Views"]
        SNP["SCD Type 2 - 2 Snapshots"]
        INT["Intermediate - 4 Models"]

        DIM["4 Dimensions"]
        FACT["4 Fact Tables"]

        RAW --> STG
        RAW --> SNP

        STG --> INT
        SNP --> INT

        STG --> DIM
        SNP --> DIM

        STG --> FACT
        INT --> FACT
        DIM --> FACT
    end

    subgraph QUALITY["Data Quality"]
        TEST["252 dbt Test Definitions"]
        ALERT["Logging and Failure Alerts"]
    end

    subgraph BI["Planned Analytics Layer"]
        DASH["Business Intelligence Dashboard"]
    end

    CT --> EL
    SQL -->|"Full refresh"| EL
    EL --> RAW

    AF -.-> SIM
    AF -.-> EL
    AF -.-> SNP
    AF -.-> STG
    AF -.-> TEST

    FACT --> TEST
    TEST -->|"Failure"| ALERT

    FACT -.-> DASH
    DIM -.-> DASH
```

The platform follows an **ELT architecture**. Data is extracted from SQL Server, loaded into PostgreSQL and transformed inside the warehouse using dbt Core.

Apache Airflow coordinates the execution of the entire pipeline.

---

## Technology Stack

| Layer | Technology | Purpose | Status |
|---|---|---|---|
| Source database | Microsoft SQL Server | Transactional ERP and e-commerce operations | ✅ Implemented |
| Business logic | T-SQL | Stored procedures, triggers and scheduling | ✅ Implemented |
| Data simulation | Python, Faker, pyodbc | Synthetic business activity | ✅ Implemented |
| Change detection | SQL Server Change Tracking | Incremental extraction of changed records | ✅ Implemented |
| Data ingestion | Python, psycopg, pyodbc | Full and incremental loading | ✅ Implemented |
| Data warehouse | PostgreSQL | Raw and analytical data storage | ✅ Implemented |
| Transformations | dbt Core | SQL-based data transformations | ✅ Implemented |
| Historical tracking | dbt Snapshots | Slowly Changing Dimensions Type 2 | ✅ Implemented |
| Data quality | dbt Tests, T-SQL, Python | Automated validation | ✅ Implemented |
| Orchestration | Apache Airflow | Scheduling, dependencies and retries | ✅ Implemented |
| Containerization | Docker Compose | Reproducible orchestration environment | ✅ Implemented |
| Business Intelligence | Metabase / Streamlit | Interactive dashboards | Planned |
| CI/CD | GitHub Actions | Automated validation and deployment | Planned |
| Cloud infrastructure | Microsoft Azure | Cloud deployment | Planned |
| Infrastructure as Code | Terraform | Infrastructure provisioning | Planned |
| Distributed processing | PySpark, Azure Databricks | Large-scale data processing | Planned |

---

## Repository Structure

| Directory / File | Description |
|---|---|
| [`source_db/`](source_db/) | SQL Server schema, views, procedures, triggers, tests and seed data |
| [`generator/`](generator/) | Python business activity simulator |
| [`dwh/`](dwh/) | PostgreSQL raw layer initialization |
| [`ingestion/`](ingestion/) | Full and incremental data ingestion |
| [`dbt_project/`](dbt_project/) | dbt transformations, snapshots and data quality tests |
| [`dbt_project/models/staging/`](dbt_project/models/staging/) | Source standardization and cleaning |
| [`dbt_project/models/intermediate/`](dbt_project/models/intermediate/) | Business calculations and aggregations |
| [`dbt_project/models/marts/`](dbt_project/models/marts/) | Dimensional models and fact tables |
| [`dbt_project/snapshots/`](dbt_project/snapshots/) | Historical product and component tracking |
| [`dbt_project/tests/`](dbt_project/tests/) | Singular business tests and SQL fixtures |
| [`orchestration/`](orchestration/) | Airflow configuration and custom Docker image |
| [`orchestration/dags/`](orchestration/dags/) | Airflow DAG definitions |
| [`checks/`](checks/) | Integration tests, diagnostic queries and validation scripts |
| [`docs/`](docs/) | Architecture and database documentation |
| [`docker-compose.yml`](docker-compose.yml) | Local Airflow infrastructure |
| [`.env.example`](.env.example) | Environment variable template |

---

# Stage 1 — Operational Database and Simulation

## Operational Database

The source database, `FurnitureSourceDB`, contains 17 normalized business tables organized into four functional domains.

| Domain | Tables |
|---|---|
| Product catalog and BOM | Ustawienia, Kategorie, Produkty, TypyCzesci, Czesci, SkladProduktu |
| Inventory | MagazynProduktow |
| Customers, sales and payments | Kraje, Klienci, Adresy, Zamowienia, PozycjeZamowienia, MetodyPlatnosci, Platnosci |
| Production planning | KalendarzProdukcji, ZleceniaProdukcyjne, PlanProdukcji |

An additional technical table, `SimulationDays`, records successfully completed daily simulations.

### Entity-Relationship Diagram

![SQL Server Source ERD](docs/erd_source.png)

### Database Features

- Normalized relational schema (3NF).
- Primary keys, foreign keys and composite keys.
- Check constraints and computed columns.
- Transactional stored procedures.
- Business rule enforcement through triggers.
- Inventory reservation management.
- Finite-capacity production scheduling.
- Bill of Materials (BOM) calculations.
- Application-level locking using `sp_getapplock`.
- Automated transactional business tests.

### Source Database Scripts

| Script | Responsibility |
|---|---|
| [`01_schema.sql`](source_db/01_schema.sql) | Creates operational tables and constraints |
| [`02_views.sql`](source_db/02_views.sql) | Creates analytical and operational views |
| [`03_procedures.sql`](source_db/03_procedures.sql) | Implements business logic and production scheduling |
| [`04_triggers.sql`](source_db/04_triggers.sql) | Enforces business rules and valid status transitions |
| [`05_tests.sql`](source_db/05_tests.sql) | Defines 22 transactional test cases |
| [`06_seed.sql`](source_db/06_seed.sql) | Initializes the catalog, BOM, inventory and calendar |
| [`07_enable_change_tracking.sql`](source_db/07_enable_change_tracking.sql) | Enables Change Tracking and snapshot isolation |
| [`08_simulation_days.sql`](source_db/08_simulation_days.sql) | Initializes the daily simulation registry |

## Synthetic Data Generation

The Python [business simulator](generator/simulate.py) generates operational data by executing SQL Server stored procedures.

The initial catalog contains:

- 6 product categories.
- 20 furniture products.
- 32 manufacturing components.
- Product-specific BOM recipes.
- A production calendar with 48 available labor hours per configured working day.

The simulator supports two execution modes.

| Mode | Purpose |
|---|---|
| `backfill` | Generates historical business activity over multiple days |
| `daily` | Simulates one business day for the automated pipeline |

Simulated business events include:

- B2B and B2C customer registration.
- Seasonal demand fluctuations.
- Customer order placement.
- Discounts and inventory reservations.
- Multiple payment attempts.
- Deferred payments.
- Production delays.
- Order cancellations and shipments.
- Monthly inventory replenishment.
- Quarterly product and component price changes.

---

# Stage 2 — Incremental Data Ingestion

The [ingestion pipeline](ingestion/extract_load.py) transfers operational data from SQL Server into the PostgreSQL warehouse, `furniture_dwh`.

The pipeline uses a hybrid loading strategy based on the characteristics of each source table.

## Loading Strategy

### Incremental Load — 9 Tables

SQL Server Change Tracking identifies inserted, updated and deleted records.

| Source Table | PostgreSQL Target |
|---|---|
| Klienci | raw.klienci |
| Adresy | raw.adresy |
| Zamowienia | raw.zamowienia |
| PozycjeZamowienia | raw.pozycje_zamowienia |
| Platnosci | raw.platnosci |
| ZleceniaProdukcyjne | raw.zlecenia_produkcyjne |
| PlanProdukcji | raw.plan_produkcji |
| Produkty | raw.produkty |
| Czesci | raw.czesci |

### Full Load — 8 Tables

Small reference and operational state tables are refreshed using transactional `TRUNCATE` and PostgreSQL `COPY`.

| Source Table | PostgreSQL Target |
|---|---|
| Ustawienia | raw.ustawienia |
| Kraje | raw.kraje |
| Kategorie | raw.kategorie |
| TypyCzesci | raw.typy_czesci |
| MetodyPlatnosci | raw.metody_platnosci |
| SkladProduktu | raw.sklad_produktu |
| MagazynProduktow | raw.magazyn_produktow |
| KalendarzProdukcji | raw.kalendarz_produkcji |

## Incremental Loading Mechanism

```mermaid
flowchart TD
    A["Read saved watermark"] --> B{"Previous version available?"}

    B -->|No| C["Initial full load"]
    B -->|Yes| D{"Version within retention window?"}

    D -->|No| E["Full resynchronization"]
    D -->|Yes| F{"New changes available?"}

    F -->|Yes| G["Extract changes with CHANGETABLE"]
    F -->|No| H["No data changes"]

    G --> I["Apply UPSERT and DELETE"]

    C --> J["Update watermark"]
    E --> J
    I --> J
    H --> J

    J --> K["Commit transaction"]
```

## Ingestion Features

- Native SQL Server Change Tracking.
- Detection of net inserts, updates and deletes.
- Consistent source reads using snapshot isolation.
- PostgreSQL bulk loading through `COPY`.
- Incremental UPSERT operations using `ON CONFLICT DO UPDATE`.
- Support for composite primary keys.
- Automatic full resynchronization after Change Tracking retention expires.
- PostgreSQL advisory locking to prevent concurrent ingestion processes.
- Transactional updates of target data and per-table watermarks.
- Dry-run mode for extraction validation.
- Execution logging and processing statistics.

## Watermark Management

Synchronization metadata is stored in `raw.etl_watermarks`.

| Column | Description |
|---|---|
| `table_name` | Source table identifier |
| `last_sync_version` | Last successfully processed Change Tracking version |
| `last_run_at` | Timestamp of the latest successful table load |
| `rows_upserted` | Number of inserted or updated records |
| `rows_deleted` | Number of processed delete operations |

Each target table and its watermark are committed within the same PostgreSQL transaction.

If an ingestion run fails, successfully committed tables retain their progress and subsequent runs can resume from their saved versions.

The Change Tracking retention period is configured for 14 days.

---

# Stage 3 — Transformations, Testing and Orchestration

The third stage introduces a modular dbt transformation project, historical tracking through SCD Type 2 snapshots, automated data quality validation and scheduled execution through Apache Airflow.

## dbt Project

The transformation layer uses:

- dbt Core `1.12.8`
- dbt-postgres `1.11.0`
- PostgreSQL
- SQL and Jinja

The project contains **29 models across three transformation layers**, supported by two historical snapshots.

## Warehouse Layers

| Layer | PostgreSQL Schema | Materialization | Count |
|---|---|---|---:|
| Raw | `raw` | Tables | 17 business tables |
| Staging | `dbt_dev_staging` | Views | 17 |
| Snapshots | `dbt_dev_snapshots` | SCD Type 2 tables | 2 |
| Intermediate | `dbt_dev_intermediate` | Tables | 4 |
| Dimensions | `dbt_dev_marts` | Tables | 4 |
| Facts | `dbt_dev_marts` | Tables | 4 |

### Staging Layer

Each source table has a corresponding `stg_*` model.

The staging layer standardizes source data through:

- English `snake_case` column names.
- Explicit data type conversions.
- Whitespace removal.
- Status normalization.
- Boolean business flags.
- Consistent date and timestamp handling.
- Preservation of ingestion metadata.

Example transformations:

| Source Column | Staging Column |
|---|---|
| `zamowienie_id` | `order_id` |
| `cena_jednostkowa` | `unit_price` |
| `wymagany_termin` | `required_date` |
| `ilosc_z_magazynu` | `quantity_from_stock` |
| `ilosc_do_produkcji` | `quantity_to_produce` |
| `data_zlozenia` | `ordered_at` |

Source definitions are maintained in [`_sources.yml`](dbt_project/models/staging/_sources.yml).

### Intermediate Layer

The intermediate layer centralizes reusable business calculations.

| Model | Responsibility |
|---|---|
| [`int_product_bom_costs`](dbt_project/models/intermediate/int_product_bom_costs.sql) | Calculates manufacturing costs and catalog margins across product and component price periods |
| [`int_order_payments`](dbt_project/models/intermediate/int_order_payments.sql) | Aggregates order values, payment amounts and settlement information |
| [`int_production_delays`](dbt_project/models/intermediate/int_production_delays.sql) | Calculates production completion variances and delays |
| [`int_daily_capacity`](dbt_project/models/intermediate/int_daily_capacity.sql) | Calculates daily labor capacity allocation and utilization |

## Historical Tracking — SCD Type 2

Product and component prices change over time. Keeping only their latest values would make historical cost and margin analysis unreliable.

The platform uses dbt snapshots with the `check` strategy to preserve observed versions of selected attributes.

| Snapshot | Unique Key | Tracked Attributes |
|---|---|---|
| `snp_products` | `produkt_id` | Catalog price, assembly hours, active status |
| `snp_parts` | `czesc_id` | Component unit cost |

Snapshot configuration is available in [`snapshots.yml`](dbt_project/snapshots/snapshots.yml).

### Example Product History

| Product ID | Catalog Price | Valid From | Valid To |
|---|---:|---|---|
| 15 | 599.00 | 2026-01-01 | 2026-04-01 |
| 15 | 649.00 | 2026-04-01 | 2026-07-01 |
| 15 | 699.00 | 2026-07-01 | NULL |

*Illustrative example.*

The product dimension uses `dbt_scd_id` as a surrogate key. Fact models resolve product versions using the business event timestamp and snapshot validity intervals.

An explicit `__UNKNOWN__` dimension member handles missing or ambiguous historical matches.

The BOM cost model combines product and component validity boundaries to calculate:

- Material cost.
- Processing hours.
- Assembly hours.
- Labor cost.
- Unit manufacturing cost.
- Catalog margin.

### Historical Data Limitations

Snapshot history begins when changes are first observed by dbt. An initial historical backfill cannot reconstruct product versions that were never captured.

The current implementation uses the latest BOM structure, component processing rates and labor rate when calculating historical costs. These attributes are candidates for additional historical tracking.

---

# Dimensional Data Model

The analytical layer follows a dimensional modeling approach with shared dimensions and four fact tables at different grains.

## Star Schema

```mermaid
flowchart TD

    DATE["dim_date"]
    CUSTOMERS["dim_customers"]
    PRODUCTS["dim_products - SCD2"]
    METHODS["dim_payment_methods"]

    ORDERS["fct_order_items"]
    PRODUCTION["fct_production_orders"]
    CAPACITY["fct_daily_capacity"]
    PAYMENTS["fct_payments"]

    DATE --> ORDERS
    DATE --> PRODUCTION
    DATE --> CAPACITY
    DATE --> PAYMENTS

    CUSTOMERS --> ORDERS
    CUSTOMERS --> PRODUCTION
    CUSTOMERS --> PAYMENTS

    PRODUCTS --> ORDERS
    PRODUCTS --> PRODUCTION

    METHODS --> PAYMENTS
```

## Dimensions

| Dimension | Grain | Description |
|---|---|---|
| [`dim_date`](dbt_project/models/marts/dimensions/dim_date.sql) | One calendar day | Calendar attributes, ISO weeks, months, quarters, years and weekends |
| [`dim_customers`](dbt_project/models/marts/dimensions/dim_customers.sql) | One customer | Customer attributes and primary address information |
| [`dim_products`](dbt_project/models/marts/dimensions/dim_products.sql) | One product version | Historical product attributes and catalog prices |
| [`dim_payment_methods`](dbt_project/models/marts/dimensions/dim_payment_methods.sql) | One payment method | Payment method attributes and deferred payment classification |

## Fact Tables

### `fct_order_items`

**Grain:** One product line within an order.

[View SQL model](dbt_project/models/marts/facts/fct_order_items.sql)

Key measures and attributes:

- Ordered quantity.
- Quantity fulfilled from inventory.
- Quantity requiring production.
- Unit price.
- Gross order line value.
- Allocated discount amount.
- Revenue after discounts.
- Cancellation status.
- Shipment timeliness.
- Historical product version.

Discount allocation uses cumulative rounding to maintain consistency between individual order lines and order-level totals.

Cancelled orders contribute zero to calculated revenue measures.

### `fct_production_orders`

**Grain:** One production order.

[View SQL model](dbt_project/models/marts/facts/fct_production_orders.sql)

Key measures and attributes:

- Production quantity.
- Recorded unit manufacturing cost.
- Required labor hours.
- Total production order cost.
- Completed production cost.
- Planned and actual completion dates.
- Production delay in days.
- Make-to-Stock versus Make-to-Order classification.

### `fct_daily_capacity`

**Grain:** One production calendar day.

[View SQL model](dbt_project/models/marts/facts/fct_daily_capacity.sql)

Key measures and attributes:

- Available labor hours.
- Labor hours allocated to customer orders.
- Labor hours allocated to inventory replenishment.
- Total allocated labor hours.
- Remaining labor capacity.
- Planned capacity utilization percentage.
- Overcapacity indicator.

### `fct_payments`

**Grain:** One payment attempt.

[View SQL model](dbt_project/models/marts/facts/fct_payments.sql)

Key measures and attributes:

- Payment amount.
- Posted amount.
- Refunded amount.
- Payment status.
- Rejection indicator.
- Deferred payment indicator.
- Payment processing time.

---

# Data Quality

Data quality validation is implemented at multiple levels, covering source business logic, transformation correctness, analytical consistency and pipeline integration.

## Test Coverage

| Test Type | Count |
|---|---:|
| T-SQL transactional business tests | 22 |
| dbt generic data tests | 235 |
| dbt singular business tests | 4 |
| dbt unit tests | 13 |
| **Total dbt test definitions** | **252** |

Additional Python and SQL integration checks are available in the [`checks/`](checks/) directory.

## Generic Data Tests

| Test | Count | Purpose |
|---|---:|---|
| `not_null` | 147 | Validates required attributes |
| `unique` | 34 | Detects duplicate identifiers |
| `relationships` | 41 | Validates referential integrity |
| `accepted_values` | 13 | Validates business statuses and allowed values |
| **Total** | **235** | |

## Singular Business Tests

Custom SQL tests validate business rules that require comparisons across columns, records or models.

| Test | Business Rule |
|---|---|
| [`assert_order_items_split_matches_quantity`](dbt_project/tests/assert_order_items_split_matches_quantity.sql) | Inventory quantity plus production quantity must equal ordered quantity |
| [`assert_daily_capacity_not_exceeded`](dbt_project/tests/assert_daily_capacity_not_exceeded.sql) | Allocated labor hours must not exceed available capacity |
| [`assert_paid_orders_match_payments`](dbt_project/tests/assert_paid_orders_match_payments.sql) | Paid orders must have sufficient posted payments and consistent settlement totals |
| [`assert_product_versions_do_not_overlap`](dbt_project/tests/assert_product_versions_do_not_overlap.sql) | Product SCD2 validity intervals must remain consistent and non-overlapping |

Each singular test returns records that violate its business rule. A successful test returns zero rows.

## Unit Tests

The project contains 13 dbt unit tests using controlled input datasets and expected output values.

| Layer | Tests | Coverage |
|---|---:|---|
| Intermediate | 4 | BOM costs, payment settlement, production delays and capacity calculations |
| Dimensions | 4 | Product history, customer addresses, payment methods and calendar generation |
| Facts | 5 | Historical product matching, discount allocation, production costs, capacity and payment attempts |

### Integration Checks

| Directory | Validation Scope |
|---|---|
| [`checks/airflow/`](checks/airflow/) | DAG configuration and post-execution pipeline validation |
| [`checks/scd2/`](checks/scd2/) | Snapshot history and validity periods |
| [`checks/bom/`](checks/bom/) | Manufacturing cost calculations |
| [`checks/business_tests/`](checks/business_tests/) | Business rule coverage |
| [`checks/dimensions/`](checks/dimensions/) | Dimension consistency |
| [`checks/order_items/`](checks/order_items/) | Order line calculations |
| [`checks/operations/`](checks/operations/) | Payment and production calculations |
| [`checks/production_and_payments/`](checks/production_and_payments/) | Fact table validation and analytical reports |

---

# Workflow Orchestration

Apache Airflow coordinates the daily execution of the complete data pipeline.

The DAG is defined in [`daily_furniture_elt_pipeline.py`](orchestration/dags/daily_furniture_elt_pipeline.py).

## DAG Configuration

| Parameter | Value |
|---|---|
| DAG ID | `daily_furniture_elt_pipeline` |
| Airflow version | 3.4.1 |
| Executor | LocalExecutor |
| Schedule | `0 6 * * *` |
| Time zone | Europe/Warsaw |
| Catchup | False |
| Maximum active runs | 1 |
| Retries per task | 2 |
| Retry delay | 2 minutes |
| Initial state | Paused |
| Operator | BashOperator |

## Pipeline Execution

| Order | Task ID | Responsibility |
|---:|---|---|
| 1 | `simulate_business_day` | Generates one day of operational activity in SQL Server |
| 2 | `extract_load_mssql_to_postgres` | Synchronizes all 17 business tables |
| 3 | `dbt_snapshot` | Captures observed product and component changes |
| 4 | `dbt_run` | Builds the 29 transformation models |
| 5 | `dbt_test` | Executes automated data quality and unit tests |

Each task depends on the successful completion of the previous task.

## Docker Infrastructure

The local orchestration environment is defined in [`docker-compose.yml`](docker-compose.yml).

| Service | Responsibility |
|---|---|
| `airflow-db` | PostgreSQL 16 metadata database for Airflow |
| `airflow-init` | Metadata migrations and administrator initialization |
| `airflow-api-server` | Airflow UI and API |
| `airflow-scheduler` | Task scheduling and execution |
| `airflow-dag-processor` | DAG parsing and processing |

The scheduler uses a [custom Docker image](orchestration/Dockerfile) containing isolated Python environments.

| Environment | Purpose |
|---|---|
| Airflow default environment | Workflow orchestration |
| `/opt/airflow/venvs/elt` | Business simulation and ingestion |
| `/opt/airflow/venvs/dbt` | dbt transformations and testing |

Separating dependencies reduces the risk of package version conflicts between Airflow, ingestion libraries and dbt.

The SQL Server source database and PostgreSQL analytical warehouse run outside the current Docker Compose stack.

---

# Reliability and Error Handling

## Idempotent Daily Simulation

The daily simulator maintains an execution registry in `dbo.SimulationDays`.

| Column | Purpose |
|---|---|
| `BusinessDate` | Unique simulated business date |
| `RunKind` | Historical baseline or daily execution |
| `RunId` | Associated Airflow run identifier |
| `RecordedAtUtc` | Registry insertion timestamp |

Before generating new business activity, the simulator checks whether the requested date has already been processed.

```mermaid
flowchart TD

    A["Requested business date"] --> B{"Already processed?"}

    B -->|Yes| C["Skip simulation"]
    B -->|No| D["Generate business activity"]

    D --> E{"Simulation successful?"}

    E -->|Yes| F["Insert execution marker"]
    F --> G["Commit transaction"]

    E -->|No| H["Rollback transaction"]
    H --> I["Airflow retry"]
    I --> B

    C --> J["Continue ingestion"]
    G --> J
```

Daily simulation changes and their execution marker are committed within the same SQL Server transaction.

If a task is retried after a successful commit, the existing execution marker prevents duplicate business activity.

The historical backfill mode uses a separate execution strategy and should only be used during controlled initialization.

## Recovery Mechanisms

| Failure Scenario | Recovery Mechanism |
|---|---|
| Interrupted daily simulation | SQL Server transaction rollback |
| Repeated business date | Execution registry prevents duplicate simulation |
| Interrupted ingestion | Per-table transactional watermarks |
| Expired Change Tracking version | Automatic full resynchronization |
| Concurrent ingestion attempts | PostgreSQL advisory lock |
| Temporary database connection failure | Airflow task retries |
| Failed dbt transformation | Downstream task execution is blocked |
| Failed data quality test | Failed DAG run and logged alert |

## Logging

The pipeline uses Python's `logging` library and Airflow task logs.

Important operational events include:

| Event | Meaning |
|---|---|
| `SIMULATION_START` | Daily simulation started |
| `SIMULATION_COMMITTED` | Business changes successfully committed |
| `SIMULATION_ERROR` | Simulation encountered an error |
| `ALREADY_DONE` | Previously processed business date detected |
| `DATE_GAP` | Gap between simulated business dates |
| `PIPELINE_RETRY` | Task scheduled for another attempt |
| `PIPELINE_ALERT` | Task failed after exhausting available retries |

Failure and retry callbacks record the DAG identifier, task identifier, run identifier, business date and attempt number.

External notification channels are planned for the cloud deployment stage.

---

# Example Analytical Queries

The analytical models support direct SQL analysis in PostgreSQL.

## Monthly Revenue and Order Volume

```sql
SELECT
    DATE_TRUNC('month', ordered_at)::date AS month,

    COUNT(DISTINCT order_id) AS orders,

    SUM(quantity) AS units_sold,

    SUM(gross_revenue) AS gross_revenue,

    SUM(revenue_after_discount) AS net_revenue

FROM dbt_dev_marts.fct_order_items

WHERE NOT is_cancelled

GROUP BY 1

ORDER BY 1;
```

## Production Capacity Above 80%

```sql
SELECT
    production_date,

    available_labor_hours,

    allocated_labor_hours,

    free_labor_hours,

    capacity_utilization_pct

FROM dbt_dev_marts.fct_daily_capacity

WHERE capacity_utilization_pct > 80

ORDER BY capacity_utilization_pct DESC;
```

## On-Time Shipment Rate

The following query evaluates shipped orders with a defined required date.

```sql
SELECT
    DATE_TRUNC('month', shipped_date)::date AS month,

    COUNT(DISTINCT order_id) AS shipped_orders,

    COUNT(DISTINCT order_id) FILTER (
        WHERE is_shipped_on_time
    ) AS on_time_orders,

    ROUND(
        100.0 *
        COUNT(DISTINCT order_id) FILTER (
            WHERE is_shipped_on_time
        )
        / NULLIF(COUNT(DISTINCT order_id), 0),
        2
    ) AS on_time_shipment_pct

FROM dbt_dev_marts.fct_order_items

WHERE shipped_date IS NOT NULL
  AND required_date IS NOT NULL
  AND NOT is_cancelled

GROUP BY 1

ORDER BY 1;
```

## Historical Product Manufacturing Costs

```sql
SELECT
    product_id,

    valid_from,

    valid_to,

    catalog_price,

    material_cost,

    labor_cost,

    unit_manufacturing_cost,

    catalog_margin

FROM dbt_dev_intermediate.int_product_bom_costs

WHERE is_cost_complete

ORDER BY
    product_id,
    valid_from;
```

Additional analytical queries are available in [`reports.sql`](checks/production_and_payments/reports.sql).

---

# Architectural Decisions

## 1. Separation of OLTP and Analytical Workloads

The operational database handles transactional workloads, inventory reservations and finite-capacity production scheduling.

Order processing uses `sp_getapplock` to coordinate concurrent production planning operations.

Moving analytical transformations and reporting to PostgreSQL reduces resource contention on the transactional system and allows analytical models to evolve independently.

## 2. SQL Server Change Tracking

Orders, payments and production jobs frequently change their status after creation.

An ingestion strategy based exclusively on increasing primary keys would miss these updates.

Change Tracking provides an efficient mechanism for identifying changed primary keys, including deleted records.

This is particularly important for production planning records that may be removed following cancellations or early production completion.

Change Tracking provides net changes since a synchronization version. It does not preserve every intermediate modification as a complete event history.

## 3. Hybrid Full and Incremental Loading

Incremental extraction is used for transactional and frequently changing tables.

Small reference and operational state tables are fully refreshed to simplify synchronization logic and maintenance.

This approach balances implementation complexity, data volume and consistency requirements.

## 4. ELT and dbt Core

Loading source data into PostgreSQL before applying analytical transformations provides:

- A reusable raw data layer.
- Version-controlled SQL transformations.
- Explicit model dependencies through `ref()` and `source()`.
- Independent transformation execution.
- Automated data quality validation.
- Data lineage generation.

## 5. Slowly Changing Dimensions Type 2

Catalog prices, component costs and assembly requirements change over time.

SCD Type 2 snapshots preserve observed historical versions and support cost and margin analysis across different periods.

Explicit validity intervals prevent current product attributes from being silently applied to historical events without a matching version.

## 6. Dimensional Modeling

Separate fact tables preserve the natural grain of different business processes.

Order lines, production orders, payment attempts and daily capacity allocations represent distinct analytical events.

Shared dimensions support consistent filtering and aggregation while reducing the risk of double-counting measures.

## 7. Idempotency and Transaction Boundaries

Airflow retries require tasks to handle repeated execution safely.

The platform implements multiple safeguards:

- A unique daily simulation registry.
- Transactional daily business simulation.
- Primary keys and UPSERT operations.
- Per-table transactional watermarks.
- Advisory locking.
- Controlled DAG concurrency.

Each system maintains its own transaction boundary. Recovery is handled through safe task re-execution and persisted synchronization state.

## 8. Airflow and dbt Responsibilities

Airflow manages workflow execution, scheduling, retries and task dependencies.

dbt manages SQL transformations, model dependencies, historical snapshots and analytical tests.

This separation keeps the orchestration layer maintainable as the number of analytical models grows.

---

# Getting Started

## Prerequisites

The current development environment uses:

- Microsoft SQL Server with TCP/IP enabled.
- PostgreSQL.
- Python 3.10 or later.
- Docker Desktop with Docker Compose.
- Git.
- SQL Server Management Studio or another compatible SQL client.
- pgAdmin or another PostgreSQL client.

The following commands use Windows PowerShell and should be executed from the repository root.

## 1. Clone the Repository

```powershell
git clone https://github.com/Szfirek/furniture-manufacturing-data-platform.git

cd furniture-manufacturing-data-platform
```

## 2. Initialize the SQL Server Database

Create a database named:

```text
FurnitureSourceDB
```

Execute the following scripts in order against the new database.

```text
source_db/01_schema.sql
source_db/02_views.sql
source_db/03_procedures.sql
source_db/04_triggers.sql
source_db/05_tests.sql
source_db/06_seed.sql
source_db/07_enable_change_tracking.sql
```

Review the transactional test results before proceeding.

Create a dedicated SQL Server login named `furniture_pipeline` with a strong password and enable SQL Server authentication for container access.

Create its database user and grant the required permissions.

<details>
<summary>SQL Server pipeline permissions</summary>

```sql
USE FurnitureSourceDB;
GO

IF DATABASE_PRINCIPAL_ID('furniture_pipeline') IS NULL
BEGIN
    CREATE USER furniture_pipeline
    FOR LOGIN furniture_pipeline;
END;
GO

GRANT SELECT ON SCHEMA::dbo
TO furniture_pipeline;

GRANT EXECUTE ON SCHEMA::dbo
TO furniture_pipeline;

GRANT EXECUTE, REFERENCES ON TYPE::dbo.TypPozycje
TO furniture_pipeline;

GRANT UPDATE ON OBJECT::dbo.Produkty (CenaKatalogowa)
TO furniture_pipeline;

GRANT UPDATE ON OBJECT::dbo.Czesci (KosztJednostkowy)
TO furniture_pipeline;

GRANT VIEW CHANGE TRACKING ON OBJECT::dbo.Zamowienia
TO furniture_pipeline;

GRANT VIEW CHANGE TRACKING ON OBJECT::dbo.PozycjeZamowienia
TO furniture_pipeline;

GRANT VIEW CHANGE TRACKING ON OBJECT::dbo.PlanProdukcji
TO furniture_pipeline;

GRANT VIEW CHANGE TRACKING ON OBJECT::dbo.Klienci
TO furniture_pipeline;

GRANT VIEW CHANGE TRACKING ON OBJECT::dbo.Adresy
TO furniture_pipeline;

GRANT VIEW CHANGE TRACKING ON OBJECT::dbo.Platnosci
TO furniture_pipeline;

GRANT VIEW CHANGE TRACKING ON OBJECT::dbo.ZleceniaProdukcyjne
TO furniture_pipeline;

GRANT VIEW CHANGE TRACKING ON OBJECT::dbo.Produkty
TO furniture_pipeline;

GRANT VIEW CHANGE TRACKING ON OBJECT::dbo.Czesci
TO furniture_pipeline;
GO
```

</details>

## 3. Initialize the PostgreSQL Warehouse

Create a PostgreSQL database named:

```text
furniture_dwh
```

Execute:

```text
dwh/01_create_raw_tables.sql
```

The PostgreSQL pipeline user must have permission to load the raw tables and create and manage dbt schemas and relations.

## 4. Configure Environment Variables

The project uses three local environment files.

| File | Purpose |
|---|---|
| `.env` | Optional host-based execution of Python scripts |
| `.env.airflow` | Airflow infrastructure credentials |
| `.env.pipeline` | Source and warehouse connections inside Docker |

Generate Airflow credentials.

```powershell
python orchestration/init_airflow_env.py
```

Create the pipeline environment file.

```powershell
Copy-Item .env.example .env.pipeline
```

Example `.env.pipeline` configuration for Docker Desktop:

```env
MSSQL_DRIVER=ODBC Driver 18 for SQL Server
MSSQL_SERVER=host.docker.internal,1433
MSSQL_DATABASE=FurnitureSourceDB
MSSQL_TRUSTED_CONNECTION=no
MSSQL_TRUST_SERVER_CERTIFICATE=yes
MSSQL_USER=furniture_pipeline
MSSQL_PASSWORD='YOUR_SQL_SERVER_PASSWORD'

PG_HOST=host.docker.internal
PG_PORT=5432
PG_DB=furniture_dwh
PG_USER=YOUR_POSTGRES_USER
PG_PASSWORD='YOUR_POSTGRES_PASSWORD'
```

Replace the placeholders with local credentials and adjust ports if necessary.

Ensure both database services accept TCP connections from Docker Desktop.

The example certificate trust setting is intended for local development.

Environment files containing credentials are excluded from version control through `.gitignore`.

## 5. Build and Start Airflow

Validate the Docker Compose configuration.

```powershell
docker compose --env-file .env.airflow config --quiet
```

Build the custom scheduler image.

```powershell
docker compose --env-file .env.airflow build airflow-scheduler
```

Start the infrastructure.

```powershell
docker compose --env-file .env.airflow up -d
```

Check service health.

```powershell
docker compose --env-file .env.airflow ps -a
```

The Airflow UI is available at:

[http://localhost:8080](http://localhost:8080)

Use the `admin` username and the `AF_ADMIN_PASSWORD` value generated in `.env.airflow`.

Keep the DAG paused until the initial historical simulation and baseline configuration are complete.

## 6. Generate Initial Historical Data

Run an initial historical simulation against a freshly initialized source database.

The following example generates 180 calendar days of activity ending yesterday.

```powershell
$HistoryThrough = (Get-Date).AddDays(-1).ToString("yyyy-MM-dd")

docker compose --env-file .env.airflow exec airflow-scheduler /opt/airflow/venvs/elt/bin/python /opt/airflow/generator/simulate.py --mode backfill --days 179 --date $HistoryThrough
```

The generator includes both the start date and end date of the simulation.

Historical backfill should be performed once during initialization. Repeating it can generate additional business records.

## 7. Initialize the Daily Simulation Registry

Open:

```text
source_db/08_simulation_days.sql
```

Set `@HistoryThrough` in the SQL query window to the actual final date of the completed historical simulation.

Example:

```sql
DECLARE @HistoryThrough date = '20260314';
```

Execute the complete script in SQL Server.

This initializes `dbo.SimulationDays` with a baseline record and grants the pipeline user access to the registry.

## 8. Validate Database Connectivity and Ingestion

Run the ingestion pipeline in dry-run mode.

```powershell
docker compose --env-file .env.airflow exec airflow-scheduler /opt/airflow/venvs/elt/bin/python /opt/airflow/ingestion/extract_load.py --dry-run
```

Validate the dbt connection.

```powershell
docker compose --env-file .env.airflow exec airflow-scheduler /opt/airflow/venvs/dbt/bin/dbt debug --project-dir /opt/airflow/dbt_project --profiles-dir /opt/airflow/dbt_project
```

Validate the dbt project configuration.

```powershell
docker compose --env-file .env.airflow exec airflow-scheduler /opt/airflow/venvs/dbt/bin/dbt parse --project-dir /opt/airflow/dbt_project --profiles-dir /opt/airflow/dbt_project --no-partial-parse
```

## 9. Validate the Airflow DAG

Check for DAG import errors.

```powershell
docker compose --env-file .env.airflow exec airflow-dag-processor airflow dags list-import-errors --local --output json
```

Run the DAG configuration checks.

```powershell
Get-Content -Raw .\checks\airflow\validate_dag.py | docker compose --env-file .env.airflow exec -T airflow-dag-processor python -
```

Expected final message:

```text
DAG validation passed
```

## 10. Run the Complete Pipeline

Enable the DAG.

```powershell
docker compose --env-file .env.airflow exec airflow-scheduler airflow dags unpause -y daily_furniture_elt_pipeline
```

Open the Airflow UI and trigger `daily_furniture_elt_pipeline`.

The optional `business_date` parameter supports manual execution for a specific date in `YYYY-MM-DD` format.

For a new installation, select the first business date following the historical simulation baseline.

Monitor the five tasks in the Airflow Graph view.

## 11. Verify the Pipeline Results

Set the business date to a successfully completed daily simulation.

```powershell
$Day = "2026-03-15"
```

Run the post-execution validation script.

```powershell
Get-Content -Raw .\checks\airflow\verify_pipeline.py | docker compose --env-file .env.airflow exec -T -w /opt/airflow airflow-scheduler /opt/airflow/venvs/elt/bin/python - $Day
```

The validation script checks:

- Daily simulation registry entries.
- Source and raw table row counts.
- Watermark availability.
- Change Tracking versions.
- Fact table row counts.
- Current snapshot version counts.
- Daily order revenue.

## Useful Commands

<details>
<summary>Airflow and Docker commands</summary>

List available DAGs.

```powershell
docker compose --env-file .env.airflow exec airflow-scheduler airflow dags list
```

Display pipeline execution history.

```powershell
docker compose --env-file .env.airflow exec airflow-scheduler airflow dags list-runs daily_furniture_elt_pipeline
```

Check scheduler logs.

```powershell
docker compose --env-file .env.airflow logs --tail 100 airflow-scheduler
```

Stop the local infrastructure while preserving named volumes.

```powershell
docker compose --env-file .env.airflow down
```

</details>

<details>
<summary>Manual dbt execution</summary>

The following commands can be executed independently inside the scheduler container after the raw layer has been populated.

### Snapshots

```powershell
docker compose --env-file .env.airflow exec airflow-scheduler /opt/airflow/venvs/dbt/bin/dbt snapshot --project-dir /opt/airflow/dbt_project --profiles-dir /opt/airflow/dbt_project
```

### Transformations

```powershell
docker compose --env-file .env.airflow exec airflow-scheduler /opt/airflow/venvs/dbt/bin/dbt run --project-dir /opt/airflow/dbt_project --profiles-dir /opt/airflow/dbt_project
```

### All dbt Tests

```powershell
docker compose --env-file .env.airflow exec airflow-scheduler /opt/airflow/venvs/dbt/bin/dbt test --project-dir /opt/airflow/dbt_project --profiles-dir /opt/airflow/dbt_project
```

### Unit Tests Only

```powershell
docker compose --env-file .env.airflow exec airflow-scheduler /opt/airflow/venvs/dbt/bin/dbt test --project-dir /opt/airflow/dbt_project --profiles-dir /opt/airflow/dbt_project --select "test_type:unit"
```

</details>

---

# Roadmap

## Stage 1 — Operational Database and Simulation

- [x] Relational database design.
- [x] SQL Server schema and constraints.
- [x] Stored procedures and business logic.
- [x] Production capacity scheduling.
- [x] Inventory reservation management.
- [x] Transactional business tests.
- [x] Synthetic business data generation.

## Stage 2 — Incremental Data Ingestion

- [x] PostgreSQL warehouse initialization.
- [x] SQL Server Change Tracking.
- [x] Full and incremental loading.
- [x] UPSERT and delete propagation.
- [x] Watermark management.
- [x] Automatic resynchronization.
- [x] Ingestion logging and dry-run mode.

## Stage 3 — Transformations, Testing and Orchestration

- [x] dbt Core project configuration.
- [x] Staging layer.
- [x] Intermediate business transformations.
- [x] SCD Type 2 snapshots.
- [x] Dimensional modeling.
- [x] Four dimension tables.
- [x] Four fact tables.
- [x] Generic data tests.
- [x] Singular business tests.
- [x] Unit tests.
- [x] Dockerized Airflow infrastructure.
- [x] Automated daily ELT pipeline.
- [x] Transactional daily simulation.
- [x] Retry handling and failure callbacks.
- [x] Pipeline integration checks.

## Stage 4 — Business Intelligence, CI and Documentation

- [ ] Interactive executive dashboard using Metabase or Streamlit.
- [ ] Revenue and margin analysis.
- [ ] Manufacturing capacity utilization.
- [ ] Shipment timeliness analysis.
- [ ] Inventory versus production fulfillment analysis.
- [ ] Historical component cost impact analysis.
- [ ] Makefile for simplified project execution.
- [ ] GitHub Actions continuous integration.
- [ ] Python code quality validation using Ruff.
- [ ] Automated dbt project validation.
- [ ] dbt documentation and lineage visualization.
- [ ] Dashboard and Airflow execution screenshots.

## Stage 5 — Cloud Deployment and Data Platform Expansion

- [ ] Microsoft Azure infrastructure.
- [ ] Infrastructure as Code using Terraform.
- [ ] Azure SQL Database compatibility assessment and migration.
- [ ] Azure Database for PostgreSQL.
- [ ] Azure Data Lake Storage Gen2.
- [ ] Bronze, Silver and Gold data layers.
- [ ] Parquet and Delta Lake storage.
- [ ] Distributed processing with PySpark.
- [ ] Azure Databricks integration.
- [ ] Performance benchmarking.
- [ ] Automated deployment with GitHub Actions.
- [ ] Container image versioning with Azure Container Registry.
- [ ] Centralized secret management with Azure Key Vault.
- [ ] Pipeline monitoring and external alerting.
- [ ] Cloud cost monitoring and optimization.

---

## Project Status

**Stages 1–3 completed. Stage 4 planned.**

The current implementation provides a locally deployed data platform covering operational data generation, incremental ingestion, dimensional transformations, automated testing and scheduled workflow orchestration.

The next development stage focuses on business intelligence, continuous integration and project documentation.

---

## Author

**Szfirek**

[GitHub Profile](https://github.com/Szfirek)