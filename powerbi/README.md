# Power BI Control Tower (`powerbi/`)

Design assets, dark theme configuration, and reporting architecture for the **Warehouse Control Tower** Power BI report connected to the PostgreSQL `gold` schema.

## Files in This Folder

- [control_tower_dark_theme.json](control_tower_dark_theme.json): Custom Power BI dark theme (`#111317` canvas, `#1B1F26` cards, `#2A303B` borders, `#FF000F` thin accent, semantic Emerald / Amber / Coral status colors). Import via **View → Themes → Browse for themes**.
- `mockups/` *(git-ignored locally)*: Reference UI mockups and 2D warehouse floor plan PNG (`warehouse_floor_plan_clean.png`, coordinate system `X: 0..100`, `Y: 0..62`).

## Data Model (Gold Star Schema)

Connect Power BI Desktop to PostgreSQL (`localhost:5432`, database `warehouse_control_tower`) and load all 9 `gold.*` tables:

- **Dimensions:** `dim_calendar`, `dim_customers`, `dim_products`, `dim_locations`
- **Facts:** `fact_orders_fulfillment`, `fact_order_items`, `fact_picking`, `fact_inventory_snapshot`, `fact_fire_safety`

**Key Relationships:**
- `dim_calendar[date]` → `fact_orders_fulfillment[order_date]` *(Active)*; optional inactive relationships to `shipped_date` and `delivered_date` for `USERELATIONSHIP`
- `dim_calendar[date]` → `fact_picking[pick_date]` *(Active)*
- `dim_customers[customer_id]` → `fact_orders_fulfillment[customer_id]`
- `dim_products[product_id]` → `fact_order_items`, `fact_picking`, `fact_inventory_snapshot`
- `dim_locations[location_id]` → `fact_picking`, `fact_inventory_snapshot`

## Report Architecture (Lean 5-Page Control Tower + Drill-Through)

| Page | Core Analyst Question | Primary Visual | Supporting Visuals |
| :--- | :--- | :--- | :--- |
| **1. Home (Process Flow)** | *Where is the fulfillment process breaking?* | End-to-end `ORDER -> PICK -> PACK -> SHIP -> DELIVER` stage cards | OTD vs. 95% target, monthly order trend, Top 3 issues |
| **2. Demand & Seasonality** | *How do holidays and seasons shift workload?* | Multi-year monthly orders (`2024–2026`) with holiday annotations | Annual totals, weekday split, peak month KPI |
| **3. Fulfillment & SLA** | *Why are 7,391 orders late?* | Lead-time waterfall by stage | Carrier performance bubble matrix, packing station load (`H1-KP`, `H1-GP`, `H3-GP`) |
| **4. Warehouse Floor (Digital Twin)** | *Where are physical bottlenecks and safety risks?* | 2D floor plan with layer toggle (*Picking Load* / *Occupancy* / *Fire Safety*) | Utilization KPIs, hourly pick profile / overdue inspection list |
| **5. Inventory & Products** | *Which SKUs drive demand and fill-rate gaps?* | ABC / Pareto demand chart | Hall occupancy bars, lowest fill-rate products table |
| **↳ Order Detail *(Drill-Through)*** | *What happened to this specific order?* | Order-to-delivery milestone timeline | Order metadata cards, line-item table |

## Fire Safety Map Setup (Scatter Chart Overlay)
1. Add a **Scatter Chart** using `gold.fact_fire_safety`:
   - **X Axis:** `x_coord` (fixed range `0` to `100`, axis & gridlines off)
   - **Y Axis:** `y_coord` (fixed range `0` to `62`, axis & gridlines off)
   - **Values:** `device_id` (*Don't summarize*)
   - **Legend:** `inspection_status` (`COMPLIANT` green, `DUE_SOON` amber, `OVERDUE` red)
   - **Tooltips:** `device_type`, `area_label`, `last_inspection_date`, `next_inspection_due`, `pressure_bar`, `inspector_id`, `notes`
2. Under **Format visual → Plot area background**, load `warehouse_floor_plan_clean.png` (*Image fit: Fit*).
