
select
    production_date,
    available_labor_hours,
    allocated_labor_hours,
    order_labor_hours,
    stock_labor_hours,
    unmatched_labor_hours,
    allocated_labor_hours - available_labor_hours as excess_hours
from {{ ref('fct_daily_capacity') }}
where allocated_labor_hours > available_labor_hours
