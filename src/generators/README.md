# Python Simulation & Data Pipeline (`src/`)

This folder contains the deterministic synthetic warehouse simulation (`src/generators/`) and the data quality / validation modules (`src/pipeline/`).

## Execution Order

The master runner [run_pipeline.py](../../run_pipeline.py) executes the core operational pipeline in strict dependency order:

| Step | Script | Output | Description |
| :--- | :--- | :--- | :--- |
| 1 | `generators/business_calendar.py` | `calendar.csv` | Baden-Württemberg calendar (`2024-01-01` to `2027-03-31`), holidays & demand/capacity multipliers |
| 2 | `generators/location.py` | `locations.csv` | 3 halls, 12 zones, `24,180` storage positions (`PALLET_STORAGE`, `BOX_STORAGE`) |
| 3 | `generators/products.py` | `product_master.csv` | `37,500` standardized product records from ABB catalog source files |
| 4 | `generators/inventory.py` | `inventory.csv` | `16,926` opening inventory positions mapped to valid products & locations |
| 5 | `generators/orders.py` | `customers.csv`, `orders.csv`, `order_items.csv` | `500` customers, `110,000` orders, `259,425` order lines |
| 6 | `generators/picking.py` | `picking.csv` | `261,053` picking tasks scheduled through `capacity_queue.py` & `working_time.py` (`0` violations) |
| 7 | `generators/packing.py` | `packing.csv` | `110,000` packing records across `H1-KP`, `H1-GP`, and `H3-GP` stations |
| 8 | `generators/shipping.py` | `shipping.csv` | `110,000` shipments (`93.28%` on-time delivery, `7,391` late) |
| 9 | `generators/finalize_order_items.py` | updates `order_items.csv` | Synchronizes picked / packed / shipped quantities and line statuses |
| 10 | `pipeline/validation.py` | console report | Cross-dataset referential integrity and business rule checks |
| 11 | `generators/check_generator_output.py` | console report | Independent key, timing, and capacity verification |
| Bonus | `generators/picking_capacity_diagnostics.py` | `data/processed/diagnostics/*.csv` | Daily hall load, hourly capacity checks, and monthly timeliness reports |

### Additional Standalone Modules

- **`generators/fire_safety.py`** → `data/processed/fire_safety.csv` (`86` sprinklers, main control valves, and hydrants aligned to `X: 0..100, Y: 0..62` 2D floor plan coordinates, with inspection dates and compliance status).
- **`pipeline/bronze.py`** → `data/bronze/*.csv` & `bronze_quality_report.csv` (injects controlled duplicates, whitespace, casing anomalies, and missing non-key fields for Bronze -> Silver ETL testing).

### Helper Modules
- `working_time.py`: Two-shift schedule (`06:30–14:45`, `14:45–22:45`), shift breaks, and working-day math.
- `capacity_queue.py`: Hall-level hourly picking capacity queue enforcement.
- `containers.py`: Container definitions (`BOX_201`–`BOX_203`, `PALLET`).

## How to Run

From the repository root:

```bash
# Install dependencies
pip install -r requirements.txt

# Run full operational simulation + validation + diagnostics
python run_pipeline.py

# Generate fire safety dataset
python src/generators/fire_safety.py

# Generate Bronze staging files with controlled DQ anomalies
python src/pipeline/bronze.py
```

*Tip: Set `WCT_PROCESSED_DIR` to override the default `data/processed/` output directory.*
