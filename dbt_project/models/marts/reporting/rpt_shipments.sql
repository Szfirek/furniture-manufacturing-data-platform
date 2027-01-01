with shipped as (
    select distinct order_id, shipped_date, required_date
    from {{ ref('rpt_order_items') }}
    where shipped_date is not null
      and required_date is not null
)

select
    order_id, shipped_date, required_date,
    cast(date_trunc('month', shipped_date) as date) as shipment_month,
    case
        when shipped_date < required_date then 'early'
        when shipped_date = required_date then 'on_deadline'
        else 'late'
    end as shipment_timing,
    shipped_date <= required_date as is_on_time,
    case when shipped_date > required_date then shipped_date - required_date else 0 end as delay_days
from shipped
