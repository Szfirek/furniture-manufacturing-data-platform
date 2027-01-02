select
    p.product_id,
    p.product_name,
    p.category_id,
    c.category_name
from {{ ref('stg_products') }} p
left join {{ ref('stg_categories') }} c on c.category_id = p.category_id
