with jobs as (
    select
        j.order_id,
        j.product_id,
        sum(j.quantity) as job_units,
        sum(j.quantity * j.unit_cost) as recorded_cost,
        count(*) filter (
            where j.quantity is null or j.quantity <= 0 or j.unit_cost is null or j.unit_cost < 0
        ) as invalid_jobs,
        case when count(*) filter (
            where j.labor_hours_per_unit is null or j.labor_hours_per_unit < 0
               or s.labor_hour_rate is null or s.labor_hour_rate < 0
               or round(j.labor_hours_per_unit * s.labor_hour_rate, 2) > j.unit_cost
        ) = 0 then sum(j.quantity * round(j.labor_hours_per_unit * s.labor_hour_rate, 2))
        end as estimated_labor
    from {{ ref('fct_production_orders') }} j
    left join {{ ref('stg_settings') }} s on s.setting_id = 1
    where j.order_id is not null
      and j.production_status in ('ZAPLANOWANE', 'W_TOKU', 'ZAKONCZONE')
    group by j.order_id, j.product_id
),
paired as (
    select
        r.order_item_key, r.order_date, r.product_id, r.product_name, r.category_name,
        r.quantity_to_produce as requested_units,
        i.unit_price,
        j.recorded_cost,
        j.estimated_labor,
        case
            when j.job_units is null then 'no_job'
            when j.invalid_jobs > 0 or i.unit_price is null or i.unit_price < 0 then 'invalid'
            when j.job_units <> r.quantity_to_produce then 'quantity_mismatch'
            else 'matched'
        end as match_status
    from {{ ref('rpt_order_items') }} r
    join {{ ref('fct_order_items') }} i on i.order_item_key = r.order_item_key
    left join jobs j on j.order_id = r.order_id and j.product_id = r.product_id
    where i.is_cancelled is false and r.quantity_to_produce > 0
)
select
    order_item_key, order_date, product_id, product_name, category_name,
    requested_units, match_status,
    case when match_status = 'matched' then requested_units else 0 end as matched_units,
    case when match_status = 'matched' then requested_units * unit_price end as catalog_value,
    case when match_status = 'matched' then recorded_cost end as manufacturing_total,
    case when match_status = 'matched' then estimated_labor end as estimated_labor_total,
    case when match_status = 'matched' then recorded_cost - estimated_labor end as estimated_material_total
from paired
