with history as (
    select
        c.product_id, c.product_version_id,
        coalesce(p.product_name, catalog.product_name) as product_name,
        coalesce(p.category_id, catalog.category_id) as category_id,
        coalesce(p.category_name, catalog.category_name, 'Unknown category') as category_name,
        c.valid_from, c.valid_to, c.is_cost_complete,
        c.catalog_price, c.material_cost, c.labor_cost,
        c.unit_manufacturing_cost, c.catalog_margin,
        lag(c.valid_to) over (partition by c.product_id order by c.valid_from) as previous_end,
        lag(c.material_cost) over (partition by c.product_id order by c.valid_from) as previous_material_cost
    from {{ ref('int_product_bom_costs') }} c
    left join {{ ref('dim_products') }} p
      on p.product_key = c.product_version_id
     and p.product_id = c.product_id
     and p.is_unknown is false
    left join {{ ref('rpt_product_catalog') }} catalog on catalog.product_id = c.product_id
)

select
    product_id, product_version_id, product_name, category_id, category_name,
    valid_from, valid_to, is_cost_complete, catalog_price, material_cost,
    labor_cost, unit_manufacturing_cost, catalog_margin,
    round(100.0 * catalog_margin / nullif(catalog_price, 0), 2) as catalog_margin_pct,
    case when previous_end = valid_from and is_cost_complete
         then material_cost - previous_material_cost
    end as material_cost_change
from history
