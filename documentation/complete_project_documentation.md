# Warehouse Control Tower — Complete Project Documentation

## 1. Project Overview

**Warehouse Control Tower** is an end-to-end data engineering and analytics project simulating a three-hall industrial distribution center in Baden-Württemberg, Germany. It covers the full analytics lifecycle:

1. **Synthetic Data Generation (Python):** Deterministic simulation of calendar, storage topology, inventory, customer orders, picking capacity queues, packing stations, shipping transit, and fire safety inspections.
2. **Controlled Data Quality Injection (Bronze):** Realistic staging anomalies (duplicates, whitespace, casing inconsistencies, missing non-key fields) to mirror real ERP/WMS extracts.
3. **Medallion Data Warehouse (PostgreSQL):** Layered `bronze`, `silver`, and `gold` schemas with automated execution via `sql/run_sql_pipeline.ps1`.
4. **Analytics & Executive Reporting (Power BI & Web Showcase):** Gold Star Schema feeding a **9-page Power BI Control Tower** (`PBIP / PBIR / TMDL`, `90+` DAX measures, What-If simulator, 2D warehouse floor plan, ABC slotting & cross-hall pick optimization) and a [live Next.js web showcase](https://warehouse-control-tower-showcase.vercel.app/).

---

## 2. Warehouse Topology & Operational Rules

### 2.1 Storage Topology (24,180 Locations across 3 Halls & 12 Zones)

| Hall | Locations | Zones | Storage Types & Picking Methods | Packing Stations |
| :--- | ---: | :--- | :--- | :--- |
| **Hall 1** | `18,500` | `01–07` | Pallet (`FORKLIFT`, `PICKING_CART`), Box (`VERTICAL_LIFT`, `PICKING_CART`) | `H1-KP-01..05` (Small), `H1-GP-01..09` (Large/Pallet) |
| **Hall 2** | `4,240` | `08–10` | Box (`VERTICAL_LIFT`), Pallet (`FORKLIFT`, `PICKING_CART`) | — |
| **Hall 3** | `1,440` | `11–12` | Pallet (`PICKING_CART`, `STAPLER`) | `H3-GP-01..02` (Large/Pallet) |
| **Total** | **`24,180`** | **`12`** | 4 picking methods, 2 storage types | **16 packing stations** |

*Packing stations are modeled as operational resources separate from the 24,180 storage positions.*

### 2.2 Business Calendar, Shifts & Capacity Queues
- **Calendar (`business_calendar.py`):** `2024-01-01` to `2027-03-31` (`1,186` days) with Baden-Württemberg public holidays, school holiday capacity factors, and seasonal demand multipliers (August summer dip, October Q4 peak, December holiday drop).
- **Shifts (`working_time.py`):** Two shifts (`EARLY`: `06:30–14:45`, `LATE`: `14:45–22:45`) with configured shift breaks (`SHIFT_BREAKS`) and no weekend/public-holiday operations.
- **Hourly Capacity Queue (`capacity_queue.py`, `picking.py`):** Enforces hall-level hourly picking limits and shift windows (`0` capacity violations).

### 2.3 Packing Classification Rules (`packing.py`)
- `> 30.0 kg` → `PALLET_SHIPMENT` (`PALLET` / `PALLET_FREIGHT`)
- `<= 30.0 kg`, `1–4` lines, and `<= 10.0 kg` → `SMALL_PACKAGE` (*Kleinpacken*, boxes `BOX_201`–`BOX_203`)
- `<= 30.0 kg` (remaining orders up to 30 kg) → `LARGE_PACKAGE` (*Großpacken*, boxes `BOX_201`–`BOX_203`)

---

## 3. Validated Dataset Summary

| Dataset | Clean Rows | Key Characteristics |
| :--- | ---: | :--- |
| `calendar.csv` | `1,186` | Daily business calendar (`2024-01-01` to `2027-03-31`) |
| `locations.csv` | `24,180` | 3 halls, 12 zones, box & pallet storage |
| `product_master.csv` | `37,500` | Standardized catalog based on ABB reference attributes |
| `inventory.csv` | `16,926` | Opening warehouse stock snapshot across storage locations |
| `customers.csv` | `500` | Simulated B2B customer master records |
| `orders.csv` | `110,000` | `34,000` (2024), `40,000` (2025), `36,000` (2026); `84.5%` cartons, `15.5%` pallets |
| `order_items.csv` | `259,425` | `2.36` avg lines/order; `40.5%` single-piece lines (`quantity = 1`) |
| `picking.csv` | `261,053` | `0` hourly capacity violations |
| `packing.csv` | `110,000` | `64,750` small, `28,210` large, `17,040` pallet shipments |
| `shipping.csv` | `110,000` | **93.28%** on-time (`102,609` on-time, `7,391` late) |
| `fire_safety.csv` | `86` | Sprinklers, main valves & hydrants (`66` compliant, `12` due ≤30d, `8` overdue) |

---

## 4. Data Quality Engineering (Bronze -> Silver)

`src/pipeline/bronze.py` injects controlled, reproducible data quality defects into raw staging CSVs (zero missing PK/FK values so referential integrity remains testable). `sql/03_transformations/02_transform_bronze_to_silver.sql` cleans and deduplicates all tables:

| Table | Bronze Rows | Silver Rows | Duplicates Removed | Missing Non-Keys | Whitespace Issues | Casing Anomalies |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: |
| `product_master` | 37,687 | 37,500 | 187 | 561 | 7,500 | 621 |
| `locations` | 24,300 | 24,180 | 120 | 240 | 1,446 | 240 |
| `inventory` | 17,010 | 16,926 | 84 | 252 | 1,183 | 336 |
| `customers` | 502 | 500 | 2 | 4 | 10 | 4 |
| `orders` | 110,550 | 110,000 | 550 | 2,200 | 7,700 | 547 |
| `order_items` | 260,722 | 259,425 | 1,297 | 3,891 | 23,346 | 0 |
| `picking` | 262,358 | 261,053 | 1,305 | 3,915 | 23,490 | 3,901 |
| `packing` | 110,550 | 110,000 | 550 | 1,100 | 17,600 | 1,644 |
| `shipping` | 110,550 | 110,000 | 550 | 3,850 | 24,200 | 3,823 |
| **Total** | **934,229** | **929,584** | **4,645** | **15,813** | **106,475** | **11,116** |

**Silver Cleaning Strategy:**
- **Deduplication:** `SELECT DISTINCT ON (business_key)` ordered by `(col IS NULL)` so the most complete record is always retained.
- **Normalization:** `UPPER(NULLIF(TRIM(col), ''))` standardizes whitespace, empty strings (`NULL`), and mixed casing (`dhl` / ` DHL ` → `DHL`).
- **Gold Imputation:** Categorical `NULL` values are coalesced to `'UNKNOWN'` (and `delivery_priority` falls back from `orders` to `shipping` before `'UNKNOWN'`).

---

## 5. Gold Star Schema

| Type | Table | Grain / Purpose |
| :--- | :--- | :--- |
| **Dimension** | `gold.dim_calendar` | One row per calendar date (holidays, seasons, capacity multipliers) |
| **Dimension** | `gold.dim_customers` | One row per customer (`customer_type`, `status`) |
| **Dimension** | `gold.dim_products` | One row per SKU (dimensions, weight, calculated `unit_volume_m3`) |
| **Dimension** | `gold.dim_locations` | One row per storage position (`hall_id`, `zone_nr`, `storage_type`, `picking_method`) |
| **Fact** | `gold.fact_orders_fulfillment` | One row per order: end-to-end timestamps, cycle times, carrier, `on_time_delivery` |
| **Fact** | `gold.fact_order_items` | One row per order line: quantities and calculated `line_fill_rate` |
| **Fact** | `gold.fact_picking` | One row per pick task: hall/zone load and `full_scan_compliant` |
| **Fact** | `gold.fact_inventory_snapshot` | One row per stock record: opening quantity by product & location |
| **Fact** | `gold.fact_fire_safety` | One row per safety device: `(x_coord, y_coord)` floor coordinates & inspection compliance |

---

## 6. Project Structure

```text
Warehouse Control Tower/
├── data/
│   ├── source/               # Source ABB catalog reference files
│   ├── bronze/               # Bronze staging CSVs & bronze_quality_report.csv
│   └── processed/            # Clean generated CSVs & diagnostics/
├── src/
│   ├── generators/           # Simulation modules, fire_safety.py & README.md
│   └── pipeline/             # bronze.py and validation.py
├── sql/
│   ├── 01_schema/            # Schema & Bronze DDL
│   ├── 02_staging/           # Bronze \copy loader & DQ validation queries
│   ├── 03_transformations/   # Silver DDL & Bronze -> Silver cleaning ETL
│   ├── 04_analytics/         # Gold star schema & fire safety fact table
│   ├── run_sql_pipeline.ps1  # Automated end-to-end psql runner
│   └── README.md             # SQL layer documentation
├── powerbi/
│   ├── Warehouse_Control_Tower.pbip
│   ├── Warehouse_Control_Tower.Report/
│   ├── Warehouse_Control_Tower.SemanticModel/
│   ├── control_tower_dark_theme.json
│   └── README.md             # Power BI design, theme & model guide
├── documentation/
│   └── complete_project_documentation.md
├── run_pipeline.py           # Master Python pipeline runner
├── requirements.txt
└── README.md                 # Root project overview
```

---

## 7. Project Deliverables & Status

- [x] Three-hall warehouse topology (`24,180` storage positions) and 16 packing stations
- [x] Baden-Württemberg business calendar, shifts, and hourly capacity queue simulation
- [x] Master Python generation & validation pipeline (`run_pipeline.py`, `validation.py`, diagnostics)
- [x] Fire safety device & inspection generator (`src/generators/fire_safety.py`) aligned to 2D floor coordinates
- [x] Bronze layer: controlled DQ anomaly injection (`src/pipeline/bronze.py`), raw tables, and validation SQL
- [x] Silver layer: deduplication, type casting, trimming/normalization, and referential integrity (`PK`/`FK`)
- [x] Gold layer: 4 dimensions + 5 fact tables (`gold.*`) and automated `psql` runner (`sql/run_sql_pipeline.ps1`)
- [x] 8-page Power BI Control Tower (`powerbi/Warehouse_Control_Tower.pbip`, 75+ DAX measures, What-If simulator, 2D floor plan)
- [x] Live interactive Next.js web showcase ([warehouse-control-tower-showcase.vercel.app](https://warehouse-control-tower-showcase.vercel.app/))

---

## 8. Data Source & Disclaimer

The product master reference is based on publicly available ABB article master data. All operational warehouse data—including customers, orders, order items, inventory quantities, timestamps, picking/packing operations, shipping records, and fire safety inspections—is synthetically generated for educational, portfolio, and data engineering purposes. No proprietary or confidential company data is included.
