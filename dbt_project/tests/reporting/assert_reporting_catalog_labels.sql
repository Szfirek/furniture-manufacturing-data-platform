select i.order_item_key, i.product_id, i.product_name, i.category_name
from {{ ref('rpt_order_items') }} i
left join {{ ref('rpt_product_catalog') }} c on c.product_id = i.product_id
where i.product_name = 'Brak wersji historycznej'
   or (c.product_name is not null and nullif(trim(i.product_name), '') is null)
   or (c.category_name is not null and i.category_name = 'Unknown category')
   or (
       i.product_key = '__UNKNOWN__' and c.product_id is not null
       and (
           i.product_name is distinct from c.product_name
           or i.category_id is distinct from c.category_id
           or i.category_name is distinct from c.category_name
       )
   )
