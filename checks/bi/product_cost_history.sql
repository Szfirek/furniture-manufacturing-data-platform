with history as (
    select
        c.product_id,
        c.valid_from,
        c.valid_to,
        c.is_cost_complete,
        c.material_cost,
        c.labor_cost,
        c.unit_manufacturing_cost,
        c.catalog_price,
        c.catalog_margin,
        round(100.0 * c.catalog_margin / nullif(c.catalog_price, 0), 2) as catalog_margin_pct,
        lag(c.valid_to) over versions as previous_end,
        lag(c.is_cost_complete) over versions as previous_complete,
        lag(c.material_cost) over versions as previous_material,
        lag(c.labor_cost) over versions as previous_labor,
        lag(c.unit_manufacturing_cost) over versions as previous_cost,
        lag(c.catalog_price) over versions as previous_price,
        lag(c.catalog_margin) over versions as previous_margin
    from dbt_dev_intermediate.int_product_bom_costs c
    window versions as (partition by c.product_id order by c.valid_from)
),
comparable as (
    select
        h.*,
        h.previous_complete and h.is_cost_complete and h.previous_end = h.valid_from as can_compare
    from history h
)
select
    p.product_name,
    p.category_name,
    c.product_id,
    c.valid_from,
    c.valid_to,
    c.is_cost_complete,
    c.material_cost,
    c.labor_cost,
    c.unit_manufacturing_cost,
    c.catalog_price,
    c.catalog_margin,
    c.catalog_margin_pct,
    case when c.can_compare then c.material_cost - c.previous_material end as material_change,
    case when c.can_compare then c.labor_cost - c.previous_labor end as labor_change,
    case when c.can_compare then c.unit_manufacturing_cost - c.previous_cost end as unit_cost_change,
    case when c.can_compare then c.catalog_price - c.previous_price end as price_change,
    case when c.can_compare then c.catalog_margin - c.previous_margin end as margin_change
from comparable c
left join dbt_dev_marts.rpt_product_catalog p on p.product_id = c.product_id
order by p.product_name, c.product_id, c.valid_from;
