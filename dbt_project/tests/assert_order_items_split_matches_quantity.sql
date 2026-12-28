select
    order_id,
    product_id,
    quantity,
    quantity_from_stock,
    quantity_to_produce,
    quantity - (quantity_from_stock + quantity_to_produce) as quantity_difference
from {{ ref('fct_order_items') }}
where quantity is null
   or (quantity_from_stock + quantity_to_produce) is distinct from quantity
