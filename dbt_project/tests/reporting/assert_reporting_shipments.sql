with expected as (
    select
        cast(date_trunc('month', shipped_date) as date) as shipment_month,
        count(distinct order_id) as total,
        count(distinct order_id) filter (where shipped_date < required_date) as early,
        count(distinct order_id) filter (where shipped_date <= required_date) as on_time
    from {{ ref('fct_order_items') }}
    where is_cancelled is false and shipped_date is not null and required_date is not null
    group by cast(date_trunc('month', shipped_date) as date)
)

select coalesce(e.shipment_month, m.shipment_month) as failing_month
from expected e
full outer join {{ ref('rpt_shipments_monthly') }} m on m.shipment_month = e.shipment_month
where e.total is distinct from m.shipped_orders
   or e.early is distinct from m.early_orders
   or e.on_time is distinct from m.early_orders + m.on_deadline_orders
   or e.total - e.on_time is distinct from m.late_orders
   or m.on_time_pct is distinct from round(100.0 * e.on_time / nullif(e.total, 0), 2)
