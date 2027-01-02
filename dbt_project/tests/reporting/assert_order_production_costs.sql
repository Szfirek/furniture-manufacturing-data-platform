select order_item_key
from {{ ref('rpt_order_production_costs') }}
where requested_units <= 0
   or (match_status = 'matched' and (
       matched_units <> requested_units
       or manufacturing_total is null or catalog_value is null
       or manufacturing_total < 0 or catalog_value < 0
       or (estimated_labor_total is null) <> (estimated_material_total is null)
       or estimated_labor_total < 0 or estimated_material_total < 0
       or estimated_labor_total + estimated_material_total <> manufacturing_total
   ))
   or (match_status <> 'matched' and (
       matched_units <> 0 or manufacturing_total is not null or catalog_value is not null
       or estimated_material_total is not null or estimated_labor_total is not null
   ))
