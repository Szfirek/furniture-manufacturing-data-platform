
with attempts as (
    select
        payment_id,
        transaction_id,
        order_id,
        payment_method_id,
        created_at,
        posted_at,
        payment_status,
        is_posted,
        is_rejected,
        payment_status = 'OCZEKUJACA' as is_pending,
        payment_status = 'ZWROCONA' as is_refunded,
        amount
    from {{ ref('stg_payments') }}
),

dates as (
    select calendar_date, date_key from {{ ref('dim_date') }}
)

select
    p.payment_id,
    p.transaction_id,
    p.order_id,
    o.customer_id,
    p.payment_method_id,
    dc.date_key as created_date_key,
    dp.date_key as posted_date_key,
    p.created_at,
    p.posted_at,
    p.payment_status,
    o.order_status,
    m.is_deferred_payment,
    p.is_posted,
    p.is_rejected,
    p.is_pending,
    p.is_refunded,
    p.amount,
    case when p.is_posted then p.amount else 0 end as posted_amount,
    case when p.is_refunded then p.amount else 0 end as refunded_amount,
    case
        when (p.is_posted or p.is_refunded) and p.posted_at >= p.created_at
        then cast(extract(epoch from (p.posted_at - p.created_at)) as bigint)
    end as posting_seconds,
    case
        when p.created_at is null then true
        when p.is_posted or p.is_refunded
            then p.posted_at is null or p.posted_at < p.created_at
        else p.posted_at is not null
    end as has_posting_time_issue
from attempts p
left join {{ ref('stg_orders') }} o on o.order_id = p.order_id
left join {{ ref('dim_payment_methods') }} m on m.payment_method_id = p.payment_method_id
left join dates dc on dc.calendar_date = cast(p.created_at as date)
left join dates dp on dp.calendar_date = cast(p.posted_at as date)
