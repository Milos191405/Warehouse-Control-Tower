# PostgreSQL Data Warehouse (`sql/`)

Layered Medallion architecture (**Bronze → Silver → Gold**) built in PostgreSQL 17 for the Warehouse Control Tower.

## Layer Overview

| Folder | Layer | Purpose |
| :--- | :--- | :--- |
| `01_schema/` | Schema & Bronze DDL | Creates `bronze`, `silver`, `gold` schemas and 10 raw `TEXT` Bronze tables |
| `02_staging/` | Bronze Ingestion & DQ | Loads CSVs via `\copy` (`01_load_bronze.sql`) and audits row counts, PK/FK completeness, duplicates, whitespace, and casing (`02_validate_bronze.sql`) |
| `03_transformations/` | Silver Layer | Creates typed Silver tables with `PK`/`FK` constraints (`01_create_silver_tables.sql`) and runs deduplication, trimming, uppercasing, and type casting (`02_transform_bronze_to_silver.sql`) |
| `04_analytics/` | Gold Star Schema | Builds 4 dimensions + 4 operational fact tables (`01_create_gold_star_schema.sql`) and loads `gold.fact_fire_safety` (`02_create_gold_fire_safety.sql`) |
| `05_kpis/` | Analytics & KPIs | Planned KPI and bottleneck SQL views feeding Power BI |

## Execution Order

Run all 8 scripts automatically with [run_sql_pipeline.ps1](run_sql_pipeline.ps1) (uses `psql`, enforces `PGCLIENTENCODING=UTF8`, stops on first error, and prints Gold row counts):

```powershell
# Full run (steps 1–8)
powershell -ExecutionPolicy Bypass -File .\sql\run_sql_pipeline.ps1

# Resume from a specific step (e.g., Gold only)
powershell -ExecutionPolicy Bypass -File .\sql\run_sql_pipeline.ps1 -FromStep 7
```

> **Note:** `01_load_bronze.sql` and `02_create_gold_fire_safety.sql` use `\copy`, which is a `psql` client meta-command and will not run inside GUI SQL extensions like VS Code SQLTools. Use `run_sql_pipeline.ps1` (or `psql`) for ETL runs and SQLTools for ad-hoc queries.

## Verified Gold Row Counts

| Table | Rows | Type |
| :--- | ---: | :--- |
| `gold.dim_calendar` | `1,186` | Dimension |
| `gold.dim_customers` | `500` | Dimension |
| `gold.dim_products` | `37,500` | Dimension |
| `gold.dim_locations` | `24,180` | Dimension |
| `gold.fact_orders_fulfillment` | `110,000` | Fact |
| `gold.fact_order_items` | `259,425` | Fact |
| `gold.fact_picking` | `261,053` | Fact |
| `gold.fact_inventory_snapshot` | `16,926` | Fact |
| `gold.fact_fire_safety` | `86` | Fact |
