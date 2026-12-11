# Warehouse Control Tower

[![CI](https://github.com/Milos191405/Warehouse-Control-Tower/actions/workflows/ci.yml/badge.svg)](https://github.com/Milos191405/Warehouse-Control-Tower/actions/workflows/ci.yml)

End-to-end data engineering and analytics platform simulating a three-hall industrial distribution center in Germany—progressing from deterministic Python simulation to a layered PostgreSQL data warehouse (`Bronze -> Silver -> Gold`) and a **10-page executive Power BI Control Tower** (PBIP / PBIR / TMDL).

> **Live Interactive Showcase:** [**warehouse-control-tower-showcase.vercel.app**](https://warehouse-control-tower-showcase.vercel.app/)  
> Explore the full analytical story, architecture, and all 10 Control Tower pages directly in the browser (built with Next.js, TypeScript & Tailwind CSS — no PostgreSQL or Power BI Desktop required).

## Architecture

```mermaid
flowchart LR
    A["Python Simulation<br/>(src/generators & run_pipeline.py)"] --> B["Bronze Layer<br/>(Raw CSV + Controlled DQ Issues)"]
    B --> C["Silver Layer<br/>(Deduplicated, Typed, Standardized)"]
    C --> D["Gold Star Schema<br/>(4 Dimensions + 8 Fact Tables)"]
    D --> E["10-Page Power BI Control Tower<br/>(PBIP · 115+ DAX · Slotting · ROI)"]
```

## Key Highlights

- **Warehouse Topology:** 3 halls (`Hall 1`, `Hall 2`, `Hall 3`), 12 zones, **24,180 storage locations**, 16 packing stations (`H1-KP`, `H1-GP`, `H3-GP`), and **86 fire safety devices** mapped to 2D architectural floor coordinates (`X: 0..100`, `Y: 0..62`).
- **Validated Dataset (2024–2026):** `110,000` orders, `259,425` order lines, `261,053` picking tasks (`100%` barcode scan compliance, `0` hourly capacity violations), `110,000` packing & shipping records (**93.3% On-Time Delivery** vs. `94.0%` SLA target), and `16,926` opening inventory positions (`1,787,348` units across `13,592` active SKUs).
- **Realistic Data Quality Engineering:** `4,645` duplicate rows, `15,813` missing non-key values, `106,475` whitespace issues, and `11,116` casing anomalies injected in Bronze and cleanly resolved in Silver.
- **Gold Star Schema:** 4 dimensions (`dim_calendar`, `dim_customers`, `dim_products`, `dim_locations`) + 8 fact tables (`fact_orders_fulfillment`, `fact_order_items`, `fact_picking`, `fact_inventory_snapshot`, `fact_fire_safety`, `fact_product_abc`, `fact_slotting_slots`, `fact_cross_hall_pick_flows`).
- **Automated Testing & CI:** Fixture-based `pytest` unit test suite protecting core simulation invariants (hall capacity queue, Bronze DQ injection, and pipeline validation rules), run automatically with `ruff` lint checks via **GitHub Actions CI** on every push and pull request.
- **Key Analytical Discoveries:**
  - Root-cause analysis across `7,391` late orders proves **Transportation** is the dominant bottleneck (**+22.7 h / +46.0% slower** on late orders: `72.1 h` vs. `49.4 h`), with **Packing Duration** as a secondary factor (**+0.20 h / +40.1%**).
  - Slotting & pick-flow analysis reveals **27.81% Cross-Hall Pick Share** (`72,610` picks outside the order's packing hall), **2,719 misplaced A-class fast-mover slots** (`2,295` Cross-Hall + `424` High Rack), and **1,580 slow/dead slots** occupying H1 & H3 Golden Zones ready to be reclaimed.
  - **Assumption-Driven Business Case (Page 10):** Scaling verified re-slotting (`57,010` misplaced A-picks) and `BOX_200` micro-carton (`27,802` small packages `<= 0.5 kg`, `42.9%`) to a `200K / yr` site projects **`816.6 h / yr` (`0.46 FTE`)** and **`~€46,297 / yr`** (`~€138.9K` over 3 years) with `~€0 CapEx`.

## 10-Page Power BI Control Tower

| Page | Focus | Highlights |
| :--- | :--- | :--- |
| **01 Executive Overview** | Operational Health & SLA | Dynamic status banner, Monthly Volume vs. OTD % (`94%` target line), Packing Type mix, Late Orders by Carrier (`UNKNOWN` in neutral gray), Priority SLA table |
| **02 Demand & Seasonality** | Multi-Year Demand Patterns | Dynamic-title `2024 vs 2025 vs 2026` monthly overlay, Peak & Lowest month callout, Mon–Fri weekday split, seasonal distribution |
| **03 Fulfillment & SLA** | Carriers, Packing & What-If | OTD % by Carrier (`94%` target), all 16 packing stations ranked descending, live **What-If Efficiency Simulator** (Batch Picking Gain % + Transit Reduction Hours) |
| **04 Warehouse Floor** | Shift Load & Equipment | Independent Hall & Year slicers, Hourly Pick Tasks (`06:00–22:00`) with dashed Hourly Average & `10:00` Peak Hour KPI, Equipment mix, Zones `01–12` by Hall |
| **05 Inventory & Products** | Stock vs. Demand Coverage | Dynamic `Stock-to-Demand` coverage KPI, Stock by Hall & Storage Type, Zones `01–12` stock distribution, Top Products with conditional formatting on Coverage % & Fill Rate % |
| **06 Order Detail** | Single-Order Traceability | Searchable Order ID + Reset button, 5-step Milestone Tracker, 4-stage Time Breakdown strip, synchronized Orders Directory (`ON-TIME` / `AT RISK` / `LATE`), Line Items & `TREATAS` Picking Trace |
| **07 Fire Safety** | 2D Digital Twin & Compliance | `70%` embedded 16:9 2D floor plan with interactive 86-device overlay + `30%` Status Donut & Alerts table, dynamic filtered titles, Selected Device inspection strip |
| **08 Delay Analysis** | Root Cause Investigation | `Late Orders`, `Avg Delay (13.1 h)`, `At-Risk (3,297)`, dynamic `Main Bottleneck`, ON-TIME vs. LATE stage breakdown, 4-stage Delay Contribution cards, native **Drill-Through** to Page 06 |
| **09 Slotting** | ABC Velocity & Re-Slotting Plan | `7,947` A-Class SKUs (`80.0%` picks), `2,719` Misplaced Fast-Movers, `1,580` Slow/Dead in H1 & H3 Prime Slots, `27.81%` Cross-Hall Pick Share, ABC Pareto, Slotting Matrix, Priority Re-Slotting Action List, Cross-Hall Pick Flows & **Future Production Extension** (Power Apps + Power Automate) |
| **10 Impact & ROI** | Business Case & Savings Simulator | Live **Site Annual Volume** switcher (`37K Model | 100K | 200K | 300K / yr`), 4 What-If assumption slicers (Coverage %, Time Saved/Pick, Labor Rate €/h, `BOX_200` Saving €), Annual Savings Breakdown & Executive Initiative Roadmap (`816.6 h / 0.46 FTE` & `~€46.3K / yr` at `200K` default) |

## Repository Documentation

| Area | Documentation | Scope |
| :--- | :--- | :--- |
| **Full Project Docs** | [documentation/complete_project_documentation.md](documentation/complete_project_documentation.md) | Complete architecture, domain rules, data dictionary, DQ metrics, and roadmap |
| **Python Simulation** | [src/generators/README.md](src/generators/README.md) | Synthetic data generators, shift/capacity rules, validation, and Bronze injection |
| **SQL & PostgreSQL** | [sql/README.md](sql/README.md) | Medallion ETL (`Bronze -> Silver -> Gold`), automated `psql` runner, and KPI layer |
| **Power BI** | [powerbi/README.md](powerbi/README.md) | 10-page PBIP/PBIR architecture, semantic model, 115+ DAX measures, ABC slotting, ROI simulator & Power Apps roadmap |

## Quick Start

### 1. Generate Datasets (Python)
```bash
pip install -r requirements.txt
python run_pipeline.py
python src/generators/fire_safety.py
python src/pipeline/bronze.py
```

### 2. Build PostgreSQL Warehouse (`Bronze -> Silver -> Gold`)
```powershell
powershell -ExecutionPolicy Bypass -File .\sql\run_sql_pipeline.ps1
```

### 3. Open in Power BI Desktop
Open `powerbi/Warehouse_Control_Tower.pbip` in Power BI Desktop (with *Store reports using enhanced metadata format* enabled in Preview Features) connected to PostgreSQL (`localhost:5432`, database `warehouse_control_tower`).

### 4. Run Automated Tests & Lint
```bash
pip install -r requirements-dev.txt
ruff check --select E9,F63,F7,F82 src tests run_pipeline.py
pytest
```

## Data Source & Disclaimer

Product reference attributes are derived from publicly available ABB article master data. All operational records—customers, orders, order items, inventory quantities, timestamps, picking/packing queues, shipping performance, and fire safety inspections—are synthetically generated for portfolio, educational, and data engineering demonstration purposes.
