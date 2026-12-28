
with jobs as (
    select
        production_order_id,
        order_id,
        product_id,
        production_status,
        is_make_to_stock,
        quantity,
        unit_cost,
        labor_hours_per_unit,
        required_labor_hours,
        created_at,
        planned_start_date,
        planned_end_date,
        completion_date
    from {{ ref('stg_production_orders') }}
),

product_matches as (
    select
        j.production_order_id,
        count(p.product_key) as product_version_matches,
        case
            when count(p.product_key) = 1 then min(p.product_key)
            else '__UNKNOWN__'
        end as product_key
    from jobs j
    left join {{ ref('dim_products') }} p
      on p.product_id = j.product_id
     and not p.is_unknown
     and p.valid_from <= j.created_at
     and (j.created_at < p.valid_to or p.valid_to is null)
    group by j.production_order_id
),

dates as (
    select calendar_date, date_key from {{ ref('dim_date') }}
)

select
    j.production_order_id,
    j.order_id,
    o.customer_id,
    j.product_id,
    m.product_key,
    m.product_version_matches,
    dc.date_key as created_date_key,
    ds.date_key as planned_start_date_key,
    de.date_key as planned_end_date_key,
    df.date_key as completion_date_key,
    j.created_at,
    j.planned_start_date,
    j.planned_end_date,
    j.completion_date,
    j.production_status,
    j.is_make_to_stock,
    j.production_status = 'ZAKONCZONE' as is_completed,
    j.quantity,
    j.unit_cost,
    j.labor_hours_per_unit,
    j.required_labor_hours,
    j.quantity * j.unit_cost as production_order_cost,
    case when j.production_status = 'ZAKONCZONE' then j.quantity else 0 end
        as completed_quantity,
    case when j.production_status = 'ZAKONCZONE' then j.quantity * j.unit_cost else 0 end
        as completed_production_cost,
    d.completion_variance_days,
    d.delay_days,
    d.is_delayed
from jobs j
join product_matches m on m.production_order_id = j.production_order_id
left join {{ ref('int_production_delays') }} d on d.production_order_id = j.production_order_id
left join {{ ref('stg_orders') }} o on o.order_id = j.order_id
left join dates dc on dc.calendar_date = cast(j.created_at as date)
left join dates ds on ds.calendar_date = j.planned_start_date
left join dates de on de.calendar_date = j.planned_end_date
left join dates df on df.calendar_date = j.completion_date
