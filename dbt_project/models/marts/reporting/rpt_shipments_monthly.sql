with counts as (
    select
        shipment_month,
        count(*) as shipped_orders,
        count(*) filter (where shipment_timing = 'early') as early_orders,
        count(*) filter (where shipment_timing = 'on_deadline') as on_deadline_orders,
        count(*) filter (where shipment_timing = 'late') as late_orders,
        round(avg(delay_days) filter (where shipment_timing = 'late'), 2) as avg_late_days
    from {{ ref('rpt_shipments') }}
    group by shipment_month
)

select
    c.*,
    round(100.0 * early_orders / nullif(shipped_orders, 0), 2) as early_pct,
    round(100.0 * (early_orders + on_deadline_orders) / nullif(shipped_orders, 0), 2) as on_time_pct,
    round(100.0 * late_orders / nullif(shipped_orders, 0), 2) as late_pct
from counts c
