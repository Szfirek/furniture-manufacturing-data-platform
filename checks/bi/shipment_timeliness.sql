with shipments as (
    select distinct order_id, shipped_date, required_date
    from dbt_dev_marts.fct_order_items
    where is_cancelled is false
      and shipped_date is not null
      and required_date is not null
),
monthly as (
    select
        cast(date_trunc('month', shipped_date) as date) as shipment_month,
        count(*) as shipped_orders,
        count(*) filter (where shipped_date < required_date) as early_orders,
        count(*) filter (where shipped_date = required_date) as on_deadline_orders,
        count(*) filter (where shipped_date > required_date) as late_orders,
        round(avg(shipped_date - required_date)
              filter (where shipped_date > required_date), 2) as avg_late_days,
        max(shipped_date - required_date)
            filter (where shipped_date > required_date) as max_late_days
    from shipments
    group by cast(date_trunc('month', shipped_date) as date)
)
select
    shipment_month,
    shipped_orders,
    early_orders,
    on_deadline_orders,
    late_orders,
    round(100.0 * early_orders / nullif(shipped_orders, 0), 2) as early_pct,
    round(100.0 * (early_orders + on_deadline_orders) / nullif(shipped_orders, 0), 2) as on_time_pct,
    round(100.0 * late_orders / nullif(shipped_orders, 0), 2) as late_pct,
    avg_late_days,
    max_late_days
from monthly
order by shipment_month desc;
