

WITH items AS (
    SELECT *
    FROM dbt_dev_marts.fct_order_items
    WHERE is_cancelled IS FALSE
),
sales AS (
    SELECT
        MIN(ordered_at) AS first_order,
        MAX(ordered_at) AS last_order,
        COUNT(*) AS line_count,
        COUNT(DISTINCT order_id) AS order_count,
        SUM(revenue_after_discount) AS order_value,
        COUNT(*) FILTER (WHERE product_version_matches = 0) AS missing_versions,
        COUNT(*) FILTER (WHERE product_version_matches > 1) AS multiple_versions,
        COUNT(*) FILTER (
            WHERE quantity_from_stock IS NULL OR quantity_to_produce IS NULL
               OR quantity IS NULL OR quantity_from_stock + quantity_to_produce <> quantity
        ) AS split_errors,
        ROUND(100.0 * SUM(quantity_from_stock) / NULLIF(SUM(quantity), 0), 2) AS stock_pct,
        ROUND(100.0 * SUM(quantity_to_produce) / NULLIF(SUM(quantity), 0), 2) AS production_pct
    FROM items
),
shipments AS (
    SELECT DISTINCT order_id, shipped_date, required_date
    FROM items
    WHERE shipped_date IS NOT NULL
),
timeliness AS (
    SELECT
        COUNT(required_date) AS eligible_orders,
        COUNT(*) FILTER (WHERE required_date IS NULL) AS missing_deadlines,
        ROUND(100.0 * COUNT(*) FILTER (WHERE shipped_date < required_date)
              / NULLIF(COUNT(required_date), 0), 2) AS early_pct,
        ROUND(100.0 * COUNT(*) FILTER (WHERE shipped_date <= required_date)
              / NULLIF(COUNT(required_date), 0), 2) AS on_time_pct
    FROM shipments
),
capacity AS (
    SELECT
        MIN(production_date) AS first_day,
        MAX(production_date) AS last_day,
        COUNT(*) FILTER (WHERE available_labor_hours > 0) AS working_days,
        COUNT(*) FILTER (
            WHERE available_labor_hours > 0
              AND allocated_labor_hours > 0.80 * available_labor_hours
        ) AS high_load_days,
        COUNT(*) FILTER (WHERE allocated_labor_hours > available_labor_hours) AS overload_days,
        ROUND(CAST(100.0 * SUM(allocated_labor_hours) FILTER (WHERE available_labor_hours > 0)
              / NULLIF(SUM(available_labor_hours) FILTER (WHERE available_labor_hours > 0), 0)
              AS numeric), 2) AS utilization_pct
    FROM dbt_dev_marts.fct_daily_capacity
),
cost_matches AS (
    SELECT
        i.order_item_key, i.quantity, i.revenue_after_discount,
        COUNT(c.product_id) AS match_count,
        MAX(c.unit_manufacturing_cost) FILTER (WHERE c.is_cost_complete) AS unit_cost
    FROM items i
    LEFT JOIN dbt_dev_intermediate.int_product_bom_costs c
      ON c.product_id = i.product_id
     AND c.valid_from <= i.ordered_at
     AND (i.ordered_at < c.valid_to OR c.valid_to IS NULL)
    GROUP BY i.order_item_key, i.quantity, i.revenue_after_discount
),
cost_coverage AS (
    SELECT
        COUNT(*) FILTER (WHERE match_count = 0) AS no_period,
        COUNT(*) FILTER (WHERE match_count > 1) AS overlapping_periods,
        COUNT(*) FILTER (WHERE match_count = 1 AND unit_cost IS NULL) AS incomplete_cost,
        COUNT(*) FILTER (WHERE match_count = 1 AND unit_cost IS NOT NULL) AS covered_items,
        SUM(revenue_after_discount) FILTER (
            WHERE match_count = 1 AND unit_cost IS NOT NULL
        ) AS covered_revenue,
        SUM(quantity * unit_cost) FILTER (
            WHERE match_count = 1 AND unit_cost IS NOT NULL
        ) AS estimated_cost
    FROM cost_matches
),
margin AS (
    SELECT c.*,
        ROUND(100.0 * COALESCE(c.covered_revenue, 0) / NULLIF(s.order_value, 0), 2)
            AS coverage_pct,
        ROUND(100.0 * (c.covered_revenue - c.estimated_cost)
              / NULLIF(c.covered_revenue, 0), 2) AS margin_pct
    FROM cost_coverage c CROSS JOIN sales s
),
-- A change to a product's catalog price alone is not a material cost change.
history AS (
    SELECT product_id, MIN(valid_from) AS first_complete_cost,
           COUNT(DISTINCT material_cost) AS material_cost_values
    FROM dbt_dev_intermediate.int_product_bom_costs
    WHERE is_cost_complete
    GROUP BY product_id
),
results AS (
    SELECT '01 Orders' AS section, 'first_order' AS metric, CAST(first_order AS text) AS result FROM sales
    UNION ALL SELECT '01 Orders', 'last_order', CAST(last_order AS text) FROM sales
    UNION ALL SELECT '01 Orders', 'order_count', CAST(order_count AS text) FROM sales
    UNION ALL SELECT '01 Orders', 'line_count', CAST(line_count AS text) FROM sales
    UNION ALL SELECT '01 Orders', 'order_value_after_discount', CAST(order_value AS text) FROM sales
    UNION ALL SELECT '01 Orders', 'missing_product_versions', CAST(missing_versions AS text) FROM sales
    UNION ALL SELECT '01 Orders', 'ambiguous_product_versions', CAST(multiple_versions AS text) FROM sales
    UNION ALL SELECT '02 Fulfillment', 'stock_pct', CAST(stock_pct AS text) FROM sales
    UNION ALL SELECT '02 Fulfillment', 'production_pct', CAST(production_pct AS text) FROM sales
    UNION ALL SELECT '02 Fulfillment', 'split_errors', CAST(split_errors AS text) FROM sales
    UNION ALL SELECT '03 Shipments', 'eligible_orders', CAST(eligible_orders AS text) FROM timeliness
    UNION ALL SELECT '03 Shipments', 'missing_deadlines', CAST(missing_deadlines AS text) FROM timeliness
    UNION ALL SELECT '03 Shipments', 'early_pct', CAST(early_pct AS text) FROM timeliness
    UNION ALL SELECT '03 Shipments', 'on_time_pct', CAST(on_time_pct AS text) FROM timeliness
    UNION ALL SELECT '04 Capacity', 'first_day', CAST(first_day AS text) FROM capacity
    UNION ALL SELECT '04 Capacity', 'last_day', CAST(last_day AS text) FROM capacity
    UNION ALL SELECT '04 Capacity', 'working_days', CAST(working_days AS text) FROM capacity
    UNION ALL SELECT '04 Capacity', 'utilization_pct', CAST(utilization_pct AS text) FROM capacity
    UNION ALL SELECT '04 Capacity', 'high_load_days', CAST(high_load_days AS text) FROM capacity
    UNION ALL SELECT '04 Capacity', 'overload_days', CAST(overload_days AS text) FROM capacity
    UNION ALL SELECT '05 Margin', 'no_period', CAST(no_period AS text) FROM margin
    UNION ALL SELECT '05 Margin', 'overlapping_periods', CAST(overlapping_periods AS text) FROM margin
    UNION ALL SELECT '05 Margin', 'incomplete_cost', CAST(incomplete_cost AS text) FROM margin
    UNION ALL SELECT '05 Margin', 'covered_items', CAST(covered_items AS text) FROM margin
    UNION ALL SELECT '05 Margin', 'coverage_pct', CAST(coverage_pct AS text) FROM margin
    UNION ALL SELECT '05 Margin', 'margin_pct', CAST(margin_pct AS text) FROM margin
    UNION ALL SELECT '06 History', 'first_product_snapshot', CAST(MIN(dbt_valid_from) AS text) FROM dbt_dev_snapshots.snp_products
    UNION ALL SELECT '06 History', 'first_part_snapshot', CAST(MIN(dbt_valid_from) AS text) FROM dbt_dev_snapshots.snp_parts
    UNION ALL SELECT '06 History', 'first_complete_cost', CAST(MIN(first_complete_cost) AS text) FROM history
    UNION ALL SELECT '06 History', 'products_with_material_cost_changes', CAST(COUNT(*) AS text) FROM history WHERE material_cost_values > 1
)
SELECT section, metric, result
FROM results
ORDER BY section, metric;
