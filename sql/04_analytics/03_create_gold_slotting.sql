-- ============================================================
-- WAREHOUSE CONTROL TOWER
-- Gold Layer - Page 09: Slotting & Fast-Mover Optimization
-- ============================================================
-- Builds three Gold analytical tables directly from existing Gold
-- star-schema tables (no raw CSV dependencies, zero row duplication):
--   1. gold.fact_product_abc         (1 row per stocked product_id)
--   2. gold.fact_slotting_slots      (1 row per inventory_id / slot)
--   3. gold.fact_cross_hall_pick_flows (aggregated Pick Hall/Zone -> Packing Area)
-- ============================================================

CREATE SCHEMA IF NOT EXISTS gold;

DROP TABLE IF EXISTS gold.fact_cross_hall_pick_flows CASCADE;
DROP TABLE IF EXISTS gold.fact_slotting_slots CASCADE;
DROP TABLE IF EXISTS gold.fact_product_abc CASCADE;

-- ============================================================
-- 1. FACT_PRODUCT_ABC (1 row per stocked SKU)
-- ============================================================
-- ABC Velocity Rules (strictly by cumulative pick share):
--   A          : SKUs cumulatively generating the first 80% of picks
--   B          : next 15% of picks (80% - 95%)
--   C          : final 5% of picks (> 95%)
--   Dead Stock : stocked SKUs with 0 picks
-- ============================================================

CREATE TABLE gold.fact_product_abc AS
WITH pick_with_pack AS (
    SELECT
        p.picking_id,
        p.order_id,
        p.product_id,
        p.hall_id AS pick_hall_id,
        p.picked_quantity,
        CASE
            WHEN o.packing_station LIKE 'H1-%' THEN '1'
            WHEN o.packing_station LIKE 'H3-%' THEN '3'
            ELSE 'UNKNOWN'
        END AS packing_hall_id,
        CASE
            WHEN o.packing_station LIKE 'H1-KP-%' THEN 'H1-KP'
            WHEN o.packing_station LIKE 'H1-GP-%' THEN 'H1-GP'
            WHEN o.packing_station LIKE 'H3-GP-%' THEN 'H3-GP'
            ELSE 'UNKNOWN'
        END AS packing_zone_code
    FROM gold.fact_picking p
    LEFT JOIN gold.fact_orders_fulfillment o
        ON p.order_id = o.order_id
),
sku_picks AS (
    SELECT
        product_id,
        COUNT(*)::INTEGER AS pick_count,
        SUM(picked_quantity)::BIGINT AS total_picked_qty,
        COUNT(DISTINCT order_id)::INTEGER AS distinct_orders,
        SUM(
            CASE
                WHEN packing_hall_id <> 'UNKNOWN' AND pick_hall_id <> packing_hall_id
                THEN 1 ELSE 0
            END
        )::INTEGER AS cross_hall_picks
    FROM pick_with_pack
    GROUP BY product_id
),
sku_dominant_packing AS (
    SELECT DISTINCT ON (product_id)
        product_id,
        packing_hall_id AS dominant_packing_hall,
        packing_zone_code AS dominant_packing_zone
    FROM (
        SELECT
            product_id,
            packing_hall_id,
            packing_zone_code,
            COUNT(*) AS cnt
        FROM pick_with_pack
        WHERE packing_hall_id <> 'UNKNOWN'
        GROUP BY product_id, packing_hall_id, packing_zone_code
    ) t
    ORDER BY product_id, cnt DESC, packing_zone_code ASC
),
sku_inventory AS (
    SELECT
        product_id,
        COUNT(*)::INTEGER AS slot_count,
        SUM(quantity)::BIGINT AS total_stock_qty
    FROM gold.fact_inventory_snapshot
    GROUP BY product_id
),
sku_base AS (
    SELECT
        inv.product_id,
        COALESCE(sp.pick_count, 0) AS pick_count,
        COALESCE(sp.total_picked_qty, 0) AS total_picked_qty,
        COALESCE(sp.distinct_orders, 0) AS distinct_orders,
        COALESCE(sp.cross_hall_picks, 0) AS cross_hall_picks,
        COALESCE(dp.dominant_packing_hall, 'UNKNOWN') AS dominant_packing_hall,
        COALESCE(dp.dominant_packing_zone, 'UNKNOWN') AS dominant_packing_zone,
        inv.slot_count,
        inv.total_stock_qty
    FROM sku_inventory inv
    LEFT JOIN sku_picks sp ON inv.product_id = sp.product_id
    LEFT JOIN sku_dominant_packing dp ON inv.product_id = dp.product_id
),
sku_ranked AS (
    SELECT
        sb.*,
        ROW_NUMBER() OVER (
            ORDER BY sb.pick_count DESC, sb.total_picked_qty DESC, sb.product_id ASC
        )::INTEGER AS pick_rank,
        SUM(sb.pick_count) OVER ()::NUMERIC AS grand_total_picks,
        SUM(sb.pick_count) OVER (
            ORDER BY sb.pick_count DESC, sb.total_picked_qty DESC, sb.product_id ASC
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        )::NUMERIC AS running_picks
    FROM sku_base sb
)
SELECT
    product_id,
    pick_count,
    total_picked_qty,
    distinct_orders,
    cross_hall_picks,
    CASE
        WHEN pick_count > 0
        THEN ROUND(cross_hall_picks::NUMERIC / pick_count, 4)
        ELSE 0.0000
    END AS cross_hall_pick_pct,
    dominant_packing_hall,
    dominant_packing_zone,
    slot_count,
    total_stock_qty,
    pick_rank,
    CASE
        WHEN grand_total_picks > 0
        THEN ROUND(running_picks / grand_total_picks, 6)
        ELSE 0.000000
    END AS cum_pick_share,
    CASE
        WHEN pick_count = 0 THEN 'Dead Stock'
        WHEN (running_picks / NULLIF(grand_total_picks, 0)) <= 0.80 THEN 'A'
        WHEN (running_picks / NULLIF(grand_total_picks, 0)) <= 0.95 THEN 'B'
        ELSE 'C'
    END AS abc_class,
    CASE
        WHEN pick_count = 0 THEN 4
        WHEN (running_picks / NULLIF(grand_total_picks, 0)) <= 0.80 THEN 1
        WHEN (running_picks / NULLIF(grand_total_picks, 0)) <= 0.95 THEN 2
        ELSE 3
    END AS abc_sort_order
FROM sku_ranked;

ALTER TABLE gold.fact_product_abc ADD PRIMARY KEY (product_id);
ALTER TABLE gold.fact_product_abc
    ADD FOREIGN KEY (product_id) REFERENCES gold.dim_products (product_id);

CREATE INDEX idx_fact_product_abc_class ON gold.fact_product_abc (abc_class);

-- ============================================================
-- 2. FACT_SLOTTING_SLOTS (1 row per occupied inventory slot)
-- ============================================================
-- Golden Zone & Slot Tier Rules (Hall + Equipment + Ergonomics + Aisle Proximity):
--   H1 Golden Zone       : Hall 1 AND (
--                            VERTICAL_LIFT (goods-to-person tower)
--                            OR PICKING_CART pallet level 1 in front 50% of zone
--                            OR PICKING_CART box level 1-3 in front 50% of zone
--                          )
--   H3 Golden Zone       : Hall 3 AND PICKING_CART pallet level 1 in front 50% of zone
--   Hall 2 (No Packing)  : Hall 2 (no packing stations -> cross-hall travel;
--                          flagged as relocation candidate ONLY for A-class fast-movers,
--                          acceptable for B/C/reserve stock)
--   Standard / Mid-Aisle : Hall 1 & Hall 3 non-prime PICKING_CART or FORKLIFT/STAPLER level 1-2
--   High Rack / Reserve  : Hall 1 & Hall 3 FORKLIFT/STAPLER level >= 3
-- ============================================================

CREATE TABLE gold.fact_slotting_slots AS
WITH zone_bounds AS (
    SELECT
        zone_nr,
        MAX(position)::NUMERIC AS max_zone_position
    FROM gold.dim_locations
    GROUP BY zone_nr
),
slot_picks AS (
    SELECT
        product_id,
        location_id,
        COUNT(*)::INTEGER AS slot_pick_count,
        SUM(picked_quantity)::BIGINT AS slot_picked_qty
    FROM gold.fact_picking
    GROUP BY product_id, location_id
),
slot_enriched AS (
    SELECT
        inv.inventory_id,
        inv.product_id,
        inv.location_id,
        loc.hall_id,
        loc.zone_nr,
        loc.storage_type,
        loc.picking_method,
        loc.position,
        loc.level,
        loc.side,
        inv.quantity AS stock_qty,
        inv.container_type,
        inv.inventory_status,
        ROUND(loc.position::NUMERIC / NULLIF(zb.max_zone_position, 0), 4) AS position_pct,
        COALESCE(sp.slot_pick_count, 0) AS slot_pick_count,
        COALESCE(sp.slot_picked_qty, 0) AS slot_picked_qty,
        abc.abc_class,
        abc.abc_sort_order,
        abc.pick_count AS sku_total_picks,
        abc.dominant_packing_hall,
        abc.dominant_packing_zone,
        CASE
            WHEN loc.hall_id = '1' AND (
                loc.picking_method = 'VERTICAL_LIFT'
                OR (
                    loc.picking_method = 'PICKING_CART'
                    AND loc.storage_type = 'PALLET_STORAGE'
                    AND loc.level = 1
                    AND (loc.position::NUMERIC / NULLIF(zb.max_zone_position, 0)) <= 0.50
                )
                OR (
                    loc.picking_method = 'PICKING_CART'
                    AND loc.storage_type = 'BOX_STORAGE'
                    AND loc.level <= 3
                    AND (loc.position::NUMERIC / NULLIF(zb.max_zone_position, 0)) <= 0.50
                )
            ) THEN 'H1 Golden Zone'
            WHEN loc.hall_id = '3'
                AND loc.picking_method = 'PICKING_CART'
                AND loc.level = 1
                AND (loc.position::NUMERIC / NULLIF(zb.max_zone_position, 0)) <= 0.50
            THEN 'H3 Golden Zone'
            WHEN loc.hall_id = '2'
            THEN 'Hall 2 (No Packing)'
            WHEN loc.picking_method IN ('FORKLIFT', 'STAPLER') AND loc.level >= 3
            THEN 'High Rack / Reserve'
            ELSE 'Standard / Mid-Aisle'
        END AS slot_tier,
        (
            abc.dominant_packing_hall <> 'UNKNOWN'
            AND loc.hall_id = abc.dominant_packing_hall
        ) AS hall_matches_packing
    FROM gold.fact_inventory_snapshot inv
    JOIN gold.dim_locations loc
        ON inv.location_id = loc.location_id
    JOIN zone_bounds zb
        ON loc.zone_nr = zb.zone_nr
    JOIN gold.fact_product_abc abc
        ON inv.product_id = abc.product_id
    LEFT JOIN slot_picks sp
        ON inv.product_id = sp.product_id
       AND inv.location_id = sp.location_id
),
slot_classified AS (
    SELECT
        se.*,
        (se.slot_tier IN ('H1 Golden Zone', 'H3 Golden Zone')) AS is_prime_slot,
        CASE
            WHEN se.abc_class = 'A' AND NOT se.hall_matches_packing
                THEN 'Misplaced Fast-Mover (Cross-Hall)'
            WHEN se.abc_class = 'A' AND se.hall_matches_packing AND se.slot_tier = 'High Rack / Reserve'
                THEN 'Misplaced Fast-Mover (High Rack)'
            WHEN se.abc_class IN ('C', 'Dead Stock') AND se.slot_tier IN ('H1 Golden Zone', 'H3 Golden Zone')
                THEN 'Slow/Dead in Prime Slot'
            WHEN se.abc_class = 'A' AND se.slot_tier IN ('H1 Golden Zone', 'H3 Golden Zone') AND se.hall_matches_packing
                THEN 'Optimal'
            ELSE 'Acceptable'
        END AS slotting_status
    FROM slot_enriched se
)
SELECT
    inventory_id,
    product_id,
    location_id,
    hall_id,
    zone_nr,
    storage_type,
    picking_method,
    position,
    level,
    side,
    position_pct,
    stock_qty,
    container_type,
    inventory_status,
    slot_pick_count,
    slot_picked_qty,
    abc_class,
    abc_sort_order,
    sku_total_picks,
    dominant_packing_hall,
    dominant_packing_zone,
    slot_tier,
    is_prime_slot,
    hall_matches_packing,
    slotting_status,
    (slotting_status LIKE 'Misplaced Fast-Mover%') AS is_misplaced_fast_mover,
    (slotting_status = 'Slow/Dead in Prime Slot') AS is_slow_or_dead_in_prime,
    CASE
        WHEN slotting_status = 'Misplaced Fast-Mover (Cross-Hall)' AND dominant_packing_hall = '1'
            THEN 'Move to H1 Golden Zone (Near ' || dominant_packing_zone || ')'
        WHEN slotting_status = 'Misplaced Fast-Mover (Cross-Hall)' AND dominant_packing_hall = '3'
            THEN 'Move to H3 Golden Zone (Near H3-GP)'
        WHEN slotting_status = 'Misplaced Fast-Mover (High Rack)' AND dominant_packing_hall = '1'
            THEN 'Lower to H1 Golden Zone (Near ' || dominant_packing_zone || ')'
        WHEN slotting_status = 'Misplaced Fast-Mover (High Rack)' AND dominant_packing_hall = '3'
            THEN 'Lower to H3 Golden Zone (Near H3-GP)'
        WHEN slotting_status = 'Slow/Dead in Prime Slot'
            THEN 'Relocate to High Rack / Hall 2 (Free Prime Slot)'
        ELSE 'Keep Current Slot'
    END AS recommended_action,
    CASE
        WHEN slotting_status = 'Misplaced Fast-Mover (Cross-Hall)' THEN 1
        WHEN slotting_status = 'Misplaced Fast-Mover (High Rack)'  THEN 2
        WHEN slotting_status = 'Slow/Dead in Prime Slot'           THEN 3
        ELSE 0
    END AS action_priority_rank,
    CASE
        WHEN slotting_status = 'Misplaced Fast-Mover (Cross-Hall)' THEN slot_pick_count * 3
        WHEN slotting_status = 'Misplaced Fast-Mover (High Rack)'  THEN slot_pick_count * 2
        WHEN slotting_status = 'Slow/Dead in Prime Slot'           THEN GREATEST(1, stock_qty::INTEGER)
        ELSE 0
    END AS re_slotting_impact_score
FROM slot_classified;

ALTER TABLE gold.fact_slotting_slots ADD PRIMARY KEY (inventory_id);
ALTER TABLE gold.fact_slotting_slots
    ADD FOREIGN KEY (product_id) REFERENCES gold.dim_products (product_id);
ALTER TABLE gold.fact_slotting_slots
    ADD FOREIGN KEY (location_id) REFERENCES gold.dim_locations (location_id);

CREATE INDEX idx_fact_slotting_abc ON gold.fact_slotting_slots (abc_class);
CREATE INDEX idx_fact_slotting_status ON gold.fact_slotting_slots (slotting_status);
CREATE INDEX idx_fact_slotting_hall_zone ON gold.fact_slotting_slots (hall_id, zone_nr);

-- ============================================================
-- 3. FACT_CROSS_HALL_PICK_FLOWS (Pick Hall/Zone -> Packing Area)
-- ============================================================
-- Aggregated directly from gold.fact_picking (PK: picking_id)
-- joined 1:1 to gold.fact_orders_fulfillment (PK: order_id).
-- ============================================================

CREATE TABLE gold.fact_cross_hall_pick_flows AS
WITH pick_flows AS (
    SELECT
        p.picking_id,
        p.order_id,
        p.hall_id AS pick_hall_id,
        p.zone_nr AS pick_zone_nr,
        p.picking_method,
        o.packing_area,
        CASE
            WHEN o.packing_station LIKE 'H1-%' THEN '1'
            WHEN o.packing_station LIKE 'H3-%' THEN '3'
            ELSE 'UNKNOWN'
        END AS packing_hall_id,
        CASE
            WHEN o.packing_station LIKE 'H1-KP-%' THEN 'H1-KP'
            WHEN o.packing_station LIKE 'H1-GP-%' THEN 'H1-GP'
            WHEN o.packing_station LIKE 'H3-GP-%' THEN 'H3-GP'
            ELSE 'UNKNOWN'
        END AS packing_zone_code,
        p.picked_quantity
    FROM gold.fact_picking p
    LEFT JOIN gold.fact_orders_fulfillment o
        ON p.order_id = o.order_id
)
SELECT
    pick_hall_id,
    pick_zone_nr,
    'Hall ' || pick_hall_id || ' / Zone ' || pick_zone_nr AS pick_hall_zone_label,
    picking_method,
    packing_hall_id,
    packing_zone_code,
    packing_area,
    (packing_hall_id <> 'UNKNOWN' AND pick_hall_id <> packing_hall_id) AS is_cross_hall,
    COUNT(*)::INTEGER AS pick_count,
    SUM(picked_quantity)::BIGINT AS total_picked_qty,
    COUNT(DISTINCT order_id)::INTEGER AS distinct_orders
FROM pick_flows
GROUP BY
    pick_hall_id,
    pick_zone_nr,
    picking_method,
    packing_hall_id,
    packing_zone_code,
    packing_area;

CREATE INDEX idx_fact_chpf_cross ON gold.fact_cross_hall_pick_flows (is_cross_hall);
CREATE INDEX idx_fact_chpf_pick_hall ON gold.fact_cross_hall_pick_flows (pick_hall_id, pick_zone_nr);
