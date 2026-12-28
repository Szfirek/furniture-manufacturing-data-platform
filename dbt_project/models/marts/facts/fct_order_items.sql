with order_lines as (
    select
        i.order_id,
        i.product_id,
        o.customer_id,
        o.shipping_address_id,
        o.ordered_at,
        o.required_date,
        o.planned_date,
        o.shipped_date,
        o.order_status,
        o.is_cancelled,
        i.quantity,
        i.quantity_from_stock,
        i.quantity_to_produce,
        i.requires_production,
        i.unit_price,
        o.discount_rate,
        i.quantity * i.unit_price as gross_amount
    from {{ ref('stg_order_items') }} i
    left join {{ ref('stg_orders') }} o on o.order_id = i.order_id
),

running_totals as (
    select
        l.*,
        sum(gross_amount) over (
            partition by order_id
            order by product_id
            rows between unbounded preceding and current row
        ) as running_gross
    from order_lines l
),

priced as (
    select
        r.*,
        round(running_gross * (1 - discount_rate), 2)
          - round((running_gross - gross_amount) * (1 - discount_rate), 2)
            as amount_after_discount
    from running_totals r
),

product_matches as (
    select
        l.order_id,
        l.product_id,
        count(p.product_key) as product_version_matches,
        case
            when count(p.product_key) = 1 then min(p.product_key)
            else '__UNKNOWN__'
        end as product_key
    from order_lines l
    left join {{ ref('dim_products') }} p
      on p.product_id = l.product_id
     and not p.is_unknown
     and p.valid_from <= l.ordered_at
     and (l.ordered_at < p.valid_to or p.valid_to is null)
    group by l.order_id, l.product_id
),

dates as (
    select date_key, calendar_date from {{ ref('dim_date') }}
)

select
    cast(l.order_id as text) || ':' || cast(l.product_id as text) as order_item_key,
    l.order_id,
    l.product_id,
    m.product_key,
    m.product_version_matches,
    l.customer_id,
    not exists (
        select 1 from {{ ref('dim_customers') }} c where c.customer_id = l.customer_id
    ) as is_customer_missing,
    l.shipping_address_id,
    d_order.date_key as order_date_key,
    d_required.date_key as required_date_key,
    d_planned.date_key as planned_date_key,
    d_shipped.date_key as shipped_date_key,
    l.ordered_at,
    l.required_date,
    l.planned_date,
    l.shipped_date,
    l.order_status,
    l.is_cancelled,
    l.quantity,
    l.quantity_from_stock,
    l.quantity_to_produce,
    l.requires_production,
    l.unit_price,
    l.discount_rate,
    l.gross_amount,
    l.gross_amount - l.amount_after_discount as discount_amount,
    l.amount_after_discount,

    case when l.is_cancelled then 0
         when not l.is_cancelled then l.gross_amount end as gross_revenue,
    case when l.is_cancelled then 0
         when not l.is_cancelled then l.amount_after_discount end as revenue_after_discount,

    l.shipped_date < l.required_date as is_shipped_before_required_date,
    l.shipped_date <= l.required_date as is_shipped_on_time
from priced l
join product_matches m on m.order_id = l.order_id and m.product_id = l.product_id
left join dates d_order on d_order.calendar_date = cast(l.ordered_at as date)
left join dates d_required on d_required.calendar_date = l.required_date
left join dates d_planned on d_planned.calendar_date = l.planned_date
left join dates d_shipped on d_shipped.calendar_date = l.shipped_date
