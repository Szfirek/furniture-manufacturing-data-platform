
select
    d.date_key as production_date_key,
    c.production_date,
    c.has_capacity,
    c.available_labor_hours,
    c.order_labor_hours,
    c.stock_labor_hours,
    c.unmatched_labor_hours,
    c.allocated_labor_hours,
    c.free_labor_hours,
    c.capacity_utilization_pct,
    c.is_over_capacity,
    c.notes
from {{ ref('int_daily_capacity') }} c
left join {{ ref('dim_date') }} d on d.calendar_date = c.production_date
