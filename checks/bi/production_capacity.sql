with daily as (
    select
        cast(date_trunc('month', production_date) as date) as production_month,
        available_labor_hours,
        allocated_labor_hours,
        order_labor_hours,
        stock_labor_hours,
        unmatched_labor_hours,
        available_labor_hours - allocated_labor_hours as free_labor_hours
    from dbt_dev_marts.fct_daily_capacity
)
select
    production_month,
    sum(available_labor_hours) as available_hours,
    sum(allocated_labor_hours) as allocated_hours,
    sum(order_labor_hours) as order_hours,
    sum(stock_labor_hours) as stock_hours,
    sum(unmatched_labor_hours) as unmatched_hours,
    sum(free_labor_hours) as free_hours,
    round(
        100.0 * sum(allocated_labor_hours) filter (where available_labor_hours > 0)
        / nullif(sum(available_labor_hours) filter (where available_labor_hours > 0), 0),
        2
    ) as utilization_pct,
    count(*) filter (
        where available_labor_hours > 0
          and allocated_labor_hours > 0.80 * available_labor_hours
    ) as high_load_days,
    count(*) filter (where allocated_labor_hours > available_labor_hours) as overload_days,
    count(*) filter (
        where allocated_labor_hours <> order_labor_hours + stock_labor_hours + unmatched_labor_hours
    ) as inconsistent_days
from daily
group by production_month
order by high_load_days desc, allocated_hours desc, production_month;
