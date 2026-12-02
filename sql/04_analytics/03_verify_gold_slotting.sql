-- ============================================================
-- WAREHOUSE CONTROL TOWER
-- Verification Queries for Page 09: Slotting & Fast-Mover Optimization
-- Run after sql/04_analytics/03_create_gold_slotting.sql
-- ============================================================

-- 1. INTEGRITY & ZERO-DUPLICATION CHECK
SELECT
    (SELECT COUNT(*) FROM gold.fact_picking) AS raw_fact_picking_rows,
    (SELECT SUM(pick_count) FROM gold.fact_product_abc) AS abc_total_picks,
    (SELECT SUM(pick_count) FROM gold.fact_cross_hall_pick_flows) AS flow_total_picks,
    (SELECT COUNT(*) FROM gold.fact_inventory_snapshot) AS raw_inventory_slots,
    (SELECT COUNT(*) FROM gold.fact_slotting_slots) AS slotting_slots_rows;

-- 2. ABC VELOCITY BREAKDOWN (SKU Count, SKU Share %, Pick Count, Pick Share %)
WITH totals AS (
    SELECT
        COUNT(*)::NUMERIC AS total_skus,
        SUM(pick_count)::NUMERIC AS total_picks
    FROM gold.fact_product_abc
)
SELECT
    a.abc_class,
    COUNT(*) AS sku_count,
    ROUND(COUNT(*) * 100.0 / t.total_skus, 2) AS sku_share_pct,
    SUM(a.pick_count) AS total_picks,
    ROUND(SUM(a.pick_count) * 100.0 / NULLIF(t.total_picks, 0), 2) AS pick_share_pct,
    MIN(a.pick_count) AS min_picks,
    MAX(a.pick_count) AS max_picks
FROM gold.fact_product_abc a
CROSS JOIN totals t
GROUP BY a.abc_class, a.abc_sort_order, t.total_skus, t.total_picks
ORDER BY a.abc_sort_order;

-- 3. GOLDEN ZONE & SLOT TIER DISTRIBUTION (H1 Golden Zone vs H3 Golden Zone vs Hall 2)
SELECT
    slot_tier,
    is_prime_slot,
    COUNT(*) AS total_slots,
    SUM(CASE WHEN abc_class = 'A' THEN 1 ELSE 0 END) AS a_slots,
    SUM(CASE WHEN abc_class = 'B' THEN 1 ELSE 0 END) AS b_slots,
    SUM(CASE WHEN abc_class = 'C' THEN 1 ELSE 0 END) AS c_slots,
    SUM(CASE WHEN abc_class = 'Dead Stock' THEN 1 ELSE 0 END) AS dead_stock_slots
FROM gold.fact_slotting_slots
GROUP BY slot_tier, is_prime_slot
ORDER BY is_prime_slot DESC, total_slots DESC;

-- 4. SLOTTING STATUS SUMMARY (Misplaced Fast-Movers & Slow/Dead in Prime Slots)
SELECT
    slotting_status,
    COUNT(*) AS slot_count,
    COUNT(DISTINCT product_id) AS distinct_skus,
    SUM(slot_pick_count) AS picks_affected
FROM gold.fact_slotting_slots
GROUP BY slotting_status
ORDER BY slot_count DESC;

-- 5. CROSS-HALL PICK SHARE % (Headline KPI)
SELECT
    SUM(pick_count) AS total_picks,
    SUM(CASE WHEN is_cross_hall THEN pick_count ELSE 0 END) AS cross_hall_picks,
    ROUND(
        SUM(CASE WHEN is_cross_hall THEN pick_count ELSE 0 END) * 100.0 / NULLIF(SUM(pick_count), 0),
        2
    ) AS cross_hall_pick_share_pct
FROM gold.fact_cross_hall_pick_flows;

-- 6. TOP 15 CROSS-HALL PICK FLOWS (Pick Hall/Zone -> Packing Area)
SELECT
    pick_hall_zone_label,
    picking_method,
    packing_zone_code,
    packing_area,
    pick_count,
    distinct_orders
FROM gold.fact_cross_hall_pick_flows
WHERE is_cross_hall = TRUE
ORDER BY pick_count DESC
LIMIT 15;

-- 7. TOP 15 PRIORITY RE-SLOTTING ACTION LIST
SELECT
    s.product_id,
    p.short_description,
    s.abc_class,
    s.slot_pick_count,
    s.location_id AS current_location,
    s.slot_tier,
    s.dominant_packing_zone AS target_packing,
    s.slotting_status,
    s.recommended_action,
    s.re_slotting_impact_score
FROM gold.fact_slotting_slots s
JOIN gold.dim_products p ON s.product_id = p.product_id
WHERE s.action_priority_rank > 0
ORDER BY s.action_priority_rank ASC, s.re_slotting_impact_score DESC
LIMIT 15;
