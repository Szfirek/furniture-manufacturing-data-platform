with totals as (
    select
        cast(date_trunc('month', order_date) as date) as order_month,
        sum(revenue_after_discount) as order_value,
        sum(covered_revenue) as covered_value,
        sum(estimated_margin) as margin_amount
    from dbt_dev_marts.rpt_order_items
    group by cast(date_trunc('month', order_date) as date)
),
monthly as (
    select
        order_month,
        order_value,
        round(100.0 * coalesce(covered_value, 0) / nullif(order_value, 0), 2) as coverage_pct,
        round(100.0 * margin_amount / nullif(covered_value, 0), 2) as margin_pct
    from totals
)
select
    m.order_month,
    m.order_value,
    p.order_value as previous_order_value,
    case when p.order_value > 0
         then round(100.0 * (m.order_value - p.order_value) / p.order_value, 2)
    end as change_pct,
    m.coverage_pct,
    m.margin_pct,
    p.margin_pct as previous_margin_pct,
    m.margin_pct - p.margin_pct as margin_change_pp
from monthly m
left join monthly p on p.order_month = m.order_month - interval '1 month'
order by m.order_month desc;
