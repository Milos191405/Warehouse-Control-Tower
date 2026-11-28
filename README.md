# Warehouse Control Tower

End-to-end data engineering and analytics platform simulating a three-hall industrial distribution center in Germany—progressing from deterministic Python simulation to a layered PostgreSQL data warehouse (`Bronze -> Silver -> Gold`) and an interactive Power BI Control Tower.

## Architecture

```mermaid
flowchart LR
    A["Python Simulation<br/>(src/generators & run_pipeline.py)"] --> B["Bronze Layer<br/>(Raw CSV + Controlled DQ Issues)"]
    B --> C["Silver Layer<br/>(Deduplicated, Typed, Standardized)"]
    C --> D["Gold Star Schema<br/>(4 Dimensions + 5 Fact Tables)"]
    D --> E["SQL KPIs & Power BI<br/>(Warehouse Control Tower)"]
```

## Key Highlights

- **Warehouse Topology:** 3 halls (`Hall 1`, `Hall 2`, `Hall 3`), 12 zones, **24,180 storage locations**, 16 packing stations (`H1-KP`, `H1-GP`, `H3-GP`), and **86 fire safety devices** mapped to 2D floor coordinates.
- **Validated Dataset (2024–2026):** `110,000` orders, `259,425` order lines, `261,053` picking tasks (`0` hourly capacity violations), `110,000` packing & shipping records (**93.28% On-Time Delivery**), and `16,926` opening inventory positions.
- **Realistic Data Quality Engineering:** `4,645` duplicate rows, `15,813` missing non-key values, `106,475` whitespace issues, and `11,116` casing anomalies injected in Bronze and cleanly resolved in Silver.
- **Gold Star Schema:** 4 dimensions (`dim_calendar`, `dim_customers`, `dim_products`, `dim_locations`) + 5 fact tables (`fact_orders_fulfillment`, `fact_order_items`, `fact_picking`, `fact_inventory_snapshot`, `fact_fire_safety`).

## Repository Documentation

| Area | Documentation | Scope |
| :--- | :--- | :--- |
| **Full Project Docs** | [documentation/complete_project_documentation.md](documentation/complete_project_documentation.md) | Complete architecture, domain rules, data dictionary, DQ metrics, and roadmap |
| **Python Simulation** | [src/generators/README.md](src/generators/README.md) | Synthetic data generators, shift/capacity rules, validation, and Bronze injection |
| **SQL & PostgreSQL** | [sql/README.md](sql/README.md) | Medallion ETL (`Bronze -> Silver -> Gold`), automated `psql` runner, and KPI layer |
| **Power BI** | [powerbi/README.md](powerbi/README.md) | Dark theme JSON, 2D warehouse floor plan, report architecture, and data model |

## Quick Start

### 1. Generate Datasets (Python)
```bash
pip install -r requirements.txt
python run_pipeline.py
python src/generators/fire_safety.py
```

### 2. Build PostgreSQL Warehouse (Bronze -> Silver -> Gold)
```powershell
powershell -ExecutionPolicy Bypass -File .\sql\run_sql_pipeline.ps1
```

### 3. Open in Power BI
Connect Power BI Desktop to PostgreSQL (`localhost:5432`, database `warehouse_control_tower`), load the `gold.*` tables, and import `powerbi/control_tower_dark_theme.json`.

## Data Source & Disclaimer

Product reference attributes are derived from publicly available ABB article master data. All operational records—customers, orders, order items, inventory quantities, timestamps, picking/packing queues, shipping performance, and fire safety inspections—are synthetically generated for portfolio, educational, and data engineering demonstration purposes.
