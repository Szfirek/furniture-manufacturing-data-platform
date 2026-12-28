with product_history as (
    select product_id, count(*) as version_count
    from dbt_dev_marts.dim_products
    where not is_unknown
    group by product_id
)
select
    (select count(*) from dbt_dev_marts.fct_order_items) as order_lines,
    (select count(*) from dbt_dev_marts.fct_daily_capacity) as production_days,
    (select count(*) from dbt_dev_intermediate.int_order_payments
        where order_status = 'OPLACONE') as paid_orders,
    (select count(*) from product_history where version_count > 1) as products_with_history;
