# Power BI Control Tower (`powerbi/`)

Design system, semantic model (TMDL), and **10-page Power BI Project (PBIP / PBIR)** for the **Warehouse Control Tower**, connected to the PostgreSQL `gold` Star Schema.

> **Live Browser Showcase:** [**warehouse-control-tower-showcase.vercel.app**](https://warehouse-control-tower-showcase.vercel.app/) — Interactive Next.js presentation of all 10 Control Tower pages for instant preview without Power BI Desktop.

## Design Standard

- **Executive Dark Theme:** [control_tower_dark_theme.json](control_tower_dark_theme.json) (`#0E131B` left navigation rail, `#111317` canvas, `#141B26` cards, `#2A3648` borders).
- **Semantic Color Coding:** Emerald `#10B981` (active / on-time / compliant), Cyan `#38BDF8` (volume / Hall 1), Amber `#F59E0B` (warnings / averages / at-risk / due soon), Coral `#EF4444` (late / overdue / bottleneck), Neutral Gray `#64748B` (`UNKNOWN` categories retained for 100% total reconciliation).
- **Embedded 2D Floor Plan:** `warehouse_floor_plan_clean.png` (`1920×1080`, `16:9`, coordinate space `X: 0..100`, `Y: 0..62`) is permanently registered under `RegisteredResources` for zero-setup rendering on Page 07.

## Semantic Model (Gold Star Schema + 115+ DAX Measures)

Connected to PostgreSQL (`localhost:5432`, database `warehouse_control_tower`) loading all 12 `gold.*` tables plus 7 What-If / scenario parameter tables (`Pack Speed Improvement`, `Transit Reduction Hours`, `Site Annual Volume`, `Re-Slotting Coverage`, `Pick Time Saved`, `Labor Rate`, `Micro-Box Saving`), `dim_abc`, `ROI Initiatives`, and a dedicated `_Measures` table organized into 11 display folders:

- **Dimensions:** `dim_calendar` *(with `month_start` & `month_short`)*, `dim_customers`, `dim_products`, `dim_locations` *(with `hall_label`)*
- **Facts:** `fact_orders_fulfillment` *(with `processing_hours`, `packing_hours`, `dispatch_hours`, `delay_hours`, `sla_outcome`)*, `fact_order_items`, `fact_picking` *(with `pick_hour`)*, `fact_inventory_snapshot`, `fact_fire_safety` *(with `hall_label`, `zone_label`)*, `fact_product_abc`, `fact_slotting_slots`, `fact_cross_hall_pick_flows`

**Key Relationships:**
- `dim_calendar[date]` → `fact_orders_fulfillment[order_date]` *(Active)*; `shipped_date` and `delivered_date` *(Inactive)*
- `dim_calendar[date]` → `fact_picking[pick_date]` *(Active)*
- `dim_customers[customer_id]` → `fact_orders_fulfillment[customer_id]`
- `dim_products[product_id]` → `fact_order_items`, `fact_picking`, `fact_inventory_snapshot`, `fact_product_abc`, `fact_slotting_slots`
- `dim_locations[location_id]` → `fact_picking`, `fact_inventory_snapshot`, `fact_slotting_slots` *(single-direction)*
- `fact_orders_fulfillment[order_id]` → `fact_order_items[order_id]` *(Active)*; `fact_picking[order_id]` filtered dynamically via `TREATAS` (`Order Pick Trace Qty`)

## 10-Page Control Tower Architecture

| Page | Core Analyst Question | Key Visuals & Interactive Features |
| :--- | :--- | :--- |
| **01 Executive Overview** | *How is the warehouse performing vs. the 94.0% OTD SLA?* | Dynamic Operational Status Banner, 4 KPI cards with YoY/target labels, Monthly Volume vs. OTD % (`94%` dashed target), Packing Type Donut, Late Orders by Carrier (`UNKNOWN` gray), SLA by Priority table |
| **02 Demand & Seasonality** | *When do seasonal, monthly, and weekday peaks occur?* | Dynamic-title Multi-Year Line Chart (`2024–2026`), automated Peak & Lowest Month label, Mon–Fri Weekday bar chart, Seasonal breakdown |
| **03 Fulfillment & SLA** | *Which carriers/stations lag, and what OTD can we recover?* | OTD % by Carrier (`94%` target), Carrier SLA & Transit table (`OCEAN_FREIGHT` `316.2 h` avg transit), all 16 Packing Stations ranked descending, **What-If Efficiency Simulator** (Batch Picking Gain `0–35%` + Transit Reduction `0–12 h`) |
| **04 Warehouse Floor** | *How does picking load distribute across shifts, halls, and equipment?* | Independent `Hall 1–3` & `Year` slicers, Hourly Pick Tasks (`06:00–22:00`) with dashed Hourly Average & `10:00` Peak Hour KPI, Equipment mix (`UNKNOWN` gray), full-width Zones `01–12` stacked columns |
| **05 Inventory & Products** | *Does opening stock match customer SKU demand?* | Dynamic `Stock-to-Demand` coverage KPI, Opening Stock by Hall & Storage Type, Zones `01–12` stock distribution, Top Products table with conditional formatting on `Stock Coverage %` & `Avg Line Fill Rate %` |
| **06 Order Detail** | *What happened to one specific order end-to-end?* | Searchable `Order ID` dropdown, Active Selection Badge, native `Reset` (`ClearAllSlicers`) button, 5-step Milestone Tracker, 4-stage Time Breakdown strip, `Orders Directory` (`ON-TIME` / `AT RISK` / `LATE`), synchronized `Order Line Items` & `Warehouse Picking Trace` |
| **07 Fire Safety** | *Where is each safety device located, and which are overdue?* | `70%` 2D Facility Floor Plan (embedded `16:9` PNG + transparent Scatter overlay) + `30%` Compliance Panel (`Device Status Distribution` Donut + `Fire Safety Alerts` table with `DataFilter` cross-filtering), dynamic filtered titles, `Reset` button, Selected Device inspection banner |
| **08 Delay Analysis** | *Where do order delays actually originate?* | 5 KPI cards (`7,391` Late, `6.7%`, `13.1 h` Avg Delay, `3,297` At-Risk, dynamic `Main Bottleneck: Transportation`), `Average Fulfillment Duration — ON-TIME vs LATE` stacked bar, 4-stage `Delay Contribution by Stage` variance cards, `Late Orders Investigation` table with native **Drill-Through** to `06 Order Detail` |
| **09 Slotting** | *Which fast-movers are misplaced, and what should we relocate next?* | 5 KPI cards (`7,947` A-Class SKUs / `80.0%` picks, `2,719` Misplaced Fast-Movers, `1,580` Slow/Dead in H1 & H3 Prime Slots, `27.81%` Cross-Hall Pick Share), `ABC Pick Velocity Pareto`, `Fast-Mover Slotting Matrix (Slot Tier × ABC Class)`, `Priority Re-Slotting Action List`, `Cross-Hall Pick Flows` & **Future Production Extension** callout |
| **10 Impact & ROI** | *What hours, FTE capacity, and annual savings can re-slotting and `BOX_200` deliver?* | `Site Annual Volume` switcher (`37K Model | 100K | 200K | 300K / yr`), 5 KPI cards (`€46,297 / yr`, `816.6 h / 0.46 FTE`, `Re-Slotting €22,674`, `BOX_200 €23,623`, `~€0 CapEx`), 4 live What-If slicers, `Annual Savings Breakdown` bar chart & `Executive Initiative Roadmap` table |

## Future Production Extension (Power Apps & Power Automate)

Power BI Desktop serves as the **read-only analytical and spatial monitoring layer**. In a production deployment, live operational write-back can extend the Control Tower via an embedded **Power Apps visual** (or **Microsoft Fabric Translytical Task Flow**) paired with **Power Automate**:
- **Live Shipment Status & Exception Management (Pages 06 / 08):** Supervisors update live shipment status (`Hold`, `Escalated`, `Reassigned`) directly into PostgreSQL/Dataverse, while Power Automate sends automated Teams/Email alerts when `delivery_margin_hours < 2h`.
- **One-Click Re-Slotting Approval (Page 09):** Shift leads approve high-priority re-slotting recommendations from the `Priority Re-Slotting Action List` to queue physical relocation tasks for the next replenishment wave.
- **Fire Safety Inspection Logging (Page 07):** Technicians mark inspections completed or report faults into `fact_fire_safety` + an immutable `fire_safety_audit_log`.
