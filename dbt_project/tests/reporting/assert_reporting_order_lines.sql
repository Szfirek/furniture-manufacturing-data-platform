with source_lines as (
    select order_item_key, revenue_after_discount, quantity
    from {{ ref('fct_order_items') }}
    where is_cancelled is false
)

select coalesce(s.order_item_key, r.order_item_key) as failing_item, r.cost_status
from source_lines s
full outer join {{ ref('rpt_order_items') }} r on r.order_item_key = s.order_item_key
where s.order_item_key is null or r.order_item_key is null
   or r.revenue_after_discount is distinct from s.revenue_after_discount
   or r.quantity is distinct from s.quantity
   or r.quantity_from_stock + r.quantity_to_produce <> r.quantity
   or r.cost_status = 'ambiguous'
   or (r.cost_status = 'covered' and (
       r.unit_manufacturing_cost is null
       or r.covered_revenue is distinct from s.revenue_after_discount
       or r.estimated_cost is distinct from s.quantity * r.unit_manufacturing_cost
       or r.estimated_margin is distinct from s.revenue_after_discount - r.estimated_cost
   ))
   or (r.cost_status <> 'covered' and (
       r.unit_manufacturing_cost is not null or r.estimated_cost is not null
       or r.covered_revenue is not null or r.estimated_margin is not null
   ))
