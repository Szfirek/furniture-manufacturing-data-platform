
with sales as (
    select
        count(distinct order_id) as order_count,
        count(*) as line_count,
        sum(revenue_after_discount) as order_value_after_discount,
        round(100.0 * sum(quantity_from_stock) / nullif(sum(quantity), 0), 2) as stock_pct,
        round(100.0 * sum(quantity_to_produce) / nullif(sum(quantity), 0), 2) as production_pct,
        count(*) filter (where cost_status = 'covered') as covered_items,
        count(*) filter (where cost_status = 'missing') as no_period,
        count(*) filter (where cost_status = 'incomplete') as incomplete_cost,
        count(*) filter (where cost_status = 'ambiguous') as overlapping_periods,
        round(100.0 * coalesce(sum(covered_revenue), 0) / nullif(sum(revenue_after_discount), 0), 2) as coverage_pct,
        round(100.0 * sum(estimated_margin) / nullif(sum(covered_revenue), 0), 2) as margin_pct
    from dbt_dev_marts.rpt_order_items
),
shipping as (
    select
        count(*) as eligible_orders,
        round(100.0 * count(*) filter (where shipment_timing = 'early') / nullif(count(*), 0), 2) as early_pct,
        round(100.0 * count(*) filter (where is_on_time) / nullif(count(*), 0), 2) as on_time_pct
    from dbt_dev_marts.rpt_shipments
),
production as (
    select
        count(*) filter (where is_high_load) as high_load_days,
        count(*) filter (where is_over_capacity) as overload_days,
        round(cast(100.0 * sum(allocated_labor_hours) filter (where available_labor_hours > 0)
          / nullif(sum(available_labor_hours) filter (where available_labor_hours > 0), 0) as numeric), 2) as utilization_pct
    from dbt_dev_marts.rpt_capacity_daily
)
select sales.*, shipping.*, production.*
from sales cross join shipping cross join production;
