with monthly as (
    select
        cast(date_trunc('month', order_date) as date) as order_month,
        category_id, category_name,
        count(distinct order_id) as order_count,
        count(*) as item_count,
        count(covered_revenue) as covered_item_count,
        sum(quantity) as units_ordered,
        sum(quantity_from_stock) as stock_units,
        sum(quantity_to_produce) as production_units,
        sum(revenue_after_discount) as order_value,
        sum(covered_revenue) as covered_revenue,
        sum(estimated_cost) as estimated_cost,
        sum(estimated_margin) as estimated_margin
    from {{ ref('rpt_order_items') }}
    group by cast(date_trunc('month', order_date) as date), category_id, category_name
)

select
    m.*,
    round(100.0 * coalesce(covered_revenue, 0) / nullif(order_value, 0), 2) as coverage_pct,
    round(100.0 * estimated_margin / nullif(covered_revenue, 0), 2) as margin_pct,
    round(100.0 * stock_units / nullif(units_ordered, 0), 2) as stock_pct,
    round(100.0 * production_units / nullif(units_ordered, 0), 2) as production_pct
from monthly m
