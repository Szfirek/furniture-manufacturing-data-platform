
with deviations as (
    select
        production_order_id,
        order_id,
        product_id,
        production_status,
        is_make_to_stock,
        planned_end_date,
        completion_date,
        case
            when production_status = 'ZAKONCZONE'
             and planned_end_date is not null
             and completion_date is not null
            then completion_date - planned_end_date
        end as completion_variance_days
    from {{ ref('stg_production_orders') }}
),

jobs as (
    select
        d.*,
        case
            when completion_variance_days < 0 then 0
            else completion_variance_days
        end as delay_days,
        completion_variance_days > 0 as is_delayed
    from deviations d
),


order_summary as (
    select
        order_id,
        count(delay_days) as order_evaluated_job_count,
        count(*) filter (where is_delayed) as order_delayed_job_count,
        max(delay_days) as order_max_delay_days
    from jobs
    where order_id is not null
    group by order_id
)

select
    j.*,
    s.order_evaluated_job_count,
    s.order_delayed_job_count,
    s.order_max_delay_days
from jobs j
left join order_summary s on s.order_id = j.order_id
