select
    production_date,
    cast(date_trunc('month', production_date) as date) as production_month,
    available_labor_hours, allocated_labor_hours,
    order_labor_hours, stock_labor_hours, unmatched_labor_hours, free_labor_hours,
    case when available_labor_hours > 0
         then round(cast(100.0 * allocated_labor_hours / nullif(available_labor_hours, 0) as numeric), 2)
    end as utilization_pct,
    available_labor_hours > 0 and allocated_labor_hours > 0.80 * available_labor_hours as is_high_load,
    allocated_labor_hours > available_labor_hours as is_over_capacity,
    case
        when allocated_labor_hours > available_labor_hours then 'over_capacity'
        when available_labor_hours = 0 then 'no_capacity'
        when allocated_labor_hours > 0.95 * available_labor_hours then 'critical'
        when allocated_labor_hours > 0.80 * available_labor_hours then 'high'
        when allocated_labor_hours > 0.60 * available_labor_hours then 'moderate'
        else 'low'
    end as load_band
from {{ ref('fct_daily_capacity') }}
