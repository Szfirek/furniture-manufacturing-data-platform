with job_totals as (
    select order_id, product_id, sum(quantity) as units,
           sum(quantity * unit_cost) as amount,
           count(*) filter (
               where quantity is null or quantity <= 0 or unit_cost is null or unit_cost < 0
           ) as invalid_jobs
    from dbt_dev_marts.fct_production_orders
    where order_id is not null
      and production_status in ('ZAPLANOWANE', 'W_TOKU', 'ZAKONCZONE')
    group by order_id, product_id
),
lines as (
    select i.product_id, cast(date_trunc('month', i.ordered_at) as date) as order_month,
           i.quantity_to_produce as demand, i.unit_price, j.amount,
           j.units = i.quantity_to_produce and j.invalid_jobs = 0 and i.unit_price >= 0 as matched
    from dbt_dev_marts.fct_order_items i
    left join job_totals j on i.order_id = j.order_id and i.product_id = j.product_id
    where i.is_cancelled is false and i.quantity_to_produce > 0
),
months as (
    select product_id, order_month, sum(demand) as requested_units,
           coalesce(sum(demand) filter (where matched), 0) as matched_units,
           sum(unit_price * demand) filter (where matched) as price,
           sum(amount) filter (where matched) as cost
    from lines
    group by product_id, order_month
)
select m.product_id, p.product_name, m.order_month, m.requested_units, m.matched_units,
       round(1.0 * m.price / nullif(m.matched_units, 0), 2) as catalog_price,
       round(1.0 * m.cost / nullif(m.matched_units, 0), 2) as unit_manufacturing_cost,
       round(1.0 * (m.price - m.cost) / nullif(m.matched_units, 0), 2) as catalog_margin,
       round(100.0 * (m.price - m.cost) / nullif(m.price, 0), 2) as catalog_margin_pct
from months m
left join dbt_dev_marts.rpt_product_catalog p on p.product_id = m.product_id
order by p.product_name, m.product_id, m.order_month;
