with daily as (
    select
        cast(date_trunc('month', order_date) as date) as order_month, category_id,
        sum(item_count) as item_count, sum(order_value) as order_value,
        sum(covered_revenue) as covered_revenue, sum(estimated_margin) as estimated_margin,
        sum(stock_units) as stock_units, sum(production_units) as production_units
    from {{ ref('rpt_sales_daily') }}
    group by cast(date_trunc('month', order_date) as date), category_id
),

monthly as (
    select * from {{ ref('rpt_sales_monthly') }}
)

select coalesce(d.order_month, m.order_month) as failing_month,
       coalesce(d.category_id, m.category_id) as category_id
from daily d
full outer join monthly m
  on d.order_month = m.order_month
 and coalesce(cast(d.category_id as text), 'unknown') = coalesce(cast(m.category_id as text), 'unknown')
where d.item_count is distinct from m.item_count
   or d.order_value is distinct from m.order_value
   or d.covered_revenue is distinct from m.covered_revenue
   or d.estimated_margin is distinct from m.estimated_margin
   or d.stock_units is distinct from m.stock_units
   or d.production_units is distinct from m.production_units
   or m.stock_units + m.production_units <> m.units_ordered
   or m.margin_pct is distinct from round(100.0 * d.estimated_margin / nullif(d.covered_revenue, 0), 2)
   or m.coverage_pct is distinct from round(100.0 * coalesce(d.covered_revenue, 0) / nullif(d.order_value, 0), 2)
