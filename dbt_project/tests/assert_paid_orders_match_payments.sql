with posted_by_order as (
    select
        order_id,
        sum(amount) as paid_amount
    from {{ ref('fct_payments') }}
    where payment_status = 'ZAKSIEGOWANA'
    group by order_id
),

paid_orders as (
    select
        o.order_id,
        o.order_total,
        o.posted_amount as intermediate_posted_amount,
        coalesce(p.paid_amount, 0) as fact_posted_amount
    from {{ ref('int_order_payments') }} o
    left join posted_by_order p on p.order_id = o.order_id
    where o.order_status = 'OPLACONE'
)

select
    order_id,
    order_total,
    intermediate_posted_amount,
    fact_posted_amount,
    order_total - fact_posted_amount as remaining_amount,
    intermediate_posted_amount is distinct from fact_posted_amount as totals_disagree
from paid_orders
where order_total is null
   or fact_posted_amount < order_total
   or intermediate_posted_amount is distinct from fact_posted_amount
