with items as (
    select
        order_item_key, order_id, product_id, product_key, ordered_at,
        shipped_date, required_date, quantity, quantity_from_stock,
        quantity_to_produce, revenue_after_discount
    from {{ ref('fct_order_items') }}
    where is_cancelled is false
),

matches as (
    select
        i.order_item_key,
        count(c.product_id) as period_count,
        max(case when c.is_cost_complete then c.unit_manufacturing_cost end) as candidate_cost
    from items i
    left join {{ ref('int_product_bom_costs') }} c
      on c.product_id = i.product_id
     and c.valid_from <= i.ordered_at
     and (i.ordered_at < c.valid_to or c.valid_to is null)
    group by i.order_item_key
),

classified as (
    select
        i.*,
        cast(i.ordered_at as date) as order_date,
        coalesce(p.product_name, catalog.product_name) as product_name,
        coalesce(p.category_id, catalog.category_id) as category_id,
        coalesce(p.category_name, catalog.category_name, 'Unknown category') as category_name,
        case
            when m.period_count = 0 then 'missing'
            when m.period_count > 1 then 'ambiguous'
            when m.candidate_cost is null then 'incomplete'
            else 'covered'
        end as cost_status,
        case when m.period_count = 1 then m.candidate_cost end as unit_manufacturing_cost
    from items i
    join matches m on m.order_item_key = i.order_item_key
    left join {{ ref('dim_products') }} p
      on p.product_key = i.product_key
     and p.product_id = i.product_id
     and p.is_unknown is false
    left join {{ ref('rpt_product_catalog') }} catalog on catalog.product_id = i.product_id
)

select
    c.*,
    case when c.cost_status = 'covered' then c.revenue_after_discount end as covered_revenue,
    c.quantity * c.unit_manufacturing_cost as estimated_cost,
    c.revenue_after_discount - c.quantity * c.unit_manufacturing_cost as estimated_margin
from classified c
