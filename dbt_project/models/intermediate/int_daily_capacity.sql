
with planned as (
    select
        p.production_date,
        sum(p.allocated_labor_hours) as allocated_labor_hours,
        sum(p.allocated_labor_hours) filter (where j.is_make_to_stock is false)
            as order_labor_hours,
        sum(p.allocated_labor_hours) filter (where j.is_make_to_stock is true)
            as stock_labor_hours,
        sum(p.allocated_labor_hours) filter (where j.production_order_id is null)
            as unmatched_labor_hours
    from {{ ref('stg_production_plan') }} p
    left join {{ ref('stg_production_orders') }} j
      on j.production_order_id = p.production_order_id
    group by p.production_date
),

calendar as (
    select
        c.production_date,
        c.notes,
        c.has_capacity,
        c.available_labor_hours,
        coalesce(p.order_labor_hours, 0) as order_labor_hours,
        coalesce(p.stock_labor_hours, 0) as stock_labor_hours,
        coalesce(p.unmatched_labor_hours, 0) as unmatched_labor_hours,
        coalesce(p.allocated_labor_hours, 0) as allocated_labor_hours
    from {{ ref('stg_production_calendar') }} c
    left join planned p on p.production_date = c.production_date
)

select
    c.*,
    available_labor_hours - allocated_labor_hours as free_labor_hours,
    round(100.0 * allocated_labor_hours / nullif(available_labor_hours, 0), 1)
        as capacity_utilization_pct,
    allocated_labor_hours > available_labor_hours as is_over_capacity
from calendar c
