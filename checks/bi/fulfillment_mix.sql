with lines as (
    select
        cast(date_trunc('month', ordered_at) as date) as order_month,
        quantity,
        quantity_from_stock,
        quantity_to_produce
    from dbt_dev_marts.fct_order_items
    where is_cancelled is false
),
monthly as (
    select
        order_month,
        sum(quantity) as ordered_units,
        sum(quantity_from_stock) as stock_units,
        sum(quantity_to_produce) as production_units,
        count(*) filter (
            where quantity is null or quantity <= 0
               or quantity_from_stock is null or quantity_from_stock < 0
               or quantity_to_produce is null or quantity_to_produce < 0
               or quantity_from_stock + quantity_to_produce <> quantity
        ) as inconsistent_lines
    from lines
    group by order_month
)
select
    order_month,
    ordered_units,
    stock_units,
    production_units,
    round(100.0 * stock_units / nullif(ordered_units, 0), 2) as stock_pct,
    round(100.0 * production_units / nullif(ordered_units, 0), 2) as production_pct,
    inconsistent_lines
from monthly
order by order_month desc;
