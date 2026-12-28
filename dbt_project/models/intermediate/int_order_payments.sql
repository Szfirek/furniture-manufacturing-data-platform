with item_totals as (
    select
        order_id,
        count(*) as item_line_count,
        sum(quantity * unit_price) as items_gross_amount
    from {{ ref('stg_order_items') }}
    group by order_id
),

payment_totals as (
    select
        p.order_id,
        count(*) as payment_attempt_count,
        count(*) filter (where p.is_posted) as posted_payment_count,
        count(*) filter (where p.is_rejected) as rejected_payment_count,
        sum(p.amount) filter (where p.is_posted) as posted_amount,
        sum(p.amount) filter (where p.payment_status = 'ZWROCONA') as refunded_amount,
        count(*) filter (
            where m.is_deferred_payment
              and p.payment_status in ('OCZEKUJACA', 'ZAKSIEGOWANA')
        ) > 0 as has_deferred_payment
    from {{ ref('stg_payments') }} p
    left join {{ ref('stg_payment_methods') }} m
      on m.payment_method_id = p.payment_method_id
    group by p.order_id
),

order_values as (
    select
        o.order_id,
        o.customer_id,
        o.order_status,
        o.is_cancelled,
        coalesce(i.item_line_count, 0) as item_line_count,
        coalesce(i.items_gross_amount, 0) as items_gross_amount,
        o.discount_rate,
        round(coalesce(i.items_gross_amount, 0) * (1 - o.discount_rate), 2)
            as items_after_discount,
        o.shipping_cost,
        coalesce(p.payment_attempt_count, 0) as payment_attempt_count,
        coalesce(p.posted_payment_count, 0) as posted_payment_count,
        coalesce(p.rejected_payment_count, 0) as rejected_payment_count,
        coalesce(p.posted_amount, 0) as posted_amount,
        coalesce(p.refunded_amount, 0) as refunded_amount,
        coalesce(p.has_deferred_payment, false) as has_deferred_payment
    from {{ ref('stg_orders') }} o
    left join item_totals i on i.order_id = o.order_id
    left join payment_totals p on p.order_id = o.order_id
),

balances as (
    select
        v.*,
        items_gross_amount - items_after_discount as discount_amount,
        items_after_discount + shipping_cost as order_total,
        items_after_discount + shipping_cost - posted_amount as remaining_amount
    from order_values v
)

select
    b.*,

    case
        when is_cancelled then 0
        when item_line_count = 0 then null
        when remaining_amount > 0 then remaining_amount
        else 0
    end as outstanding_amount,
    case
        when not is_cancelled and item_line_count > 0 then remaining_amount <= 0
    end as is_fully_paid
from balances b
