
with timeline as (
    select *,
           lead(valid_from) over (partition by product_id order by valid_from) as next_start
    from dbt_dev_intermediate.int_product_bom_costs
),
open_counts as (
    select product_id, count(*) as n
    from timeline
    where valid_to is null
    group by product_id
),
key_issues as (
    select coalesce(p.product_id, o.product_id) as product_id
    from dbt_dev_staging.stg_products p
    full outer join open_counts o on o.product_id = p.product_id
    where p.product_id is null or coalesce(o.n, 0) <> 1
)
select
    (select count(*) from dbt_dev_staging.stg_products) as source_products,
    count(*) as total_periods,
    count(*) filter (where valid_to is null) as current_periods,
    (select count(*) from key_issues) as current_key_issues,
    count(*) filter (where valid_to is null and not is_cost_complete) as current_incomplete,
    count(*) filter (where valid_to is not null and not is_cost_complete) as historical_incomplete,
    count(*) filter (
        where valid_from is null or valid_to <= valid_from
           or (next_start is not null and (valid_to is null or valid_to > next_start))
    ) as invalid_periods,
    count(*) filter (where is_cost_complete and unit_manufacturing_cost is null
                      or not is_cost_complete and
                         (unit_manufacturing_cost is not null or catalog_margin is not null))
        as inconsistent_costs
from timeline;



with components as (
    select
        b.product_id,
        sum(b.quantity_per_product * c.unit_cost) as materials,
        sum(b.quantity_per_product * t.labor_hours_per_unit) as processing
    from dbt_dev_staging.stg_product_bom b
    join dbt_dev_staging.stg_parts c on c.part_id = b.part_id
    join dbt_dev_staging.stg_part_types t on t.part_type_id = c.part_type_id
    group by b.product_id
),
expected as (
    select
        p.product_id, p.catalog_price, p.is_active, p.assembly_hours,
        c.materials,
        c.processing + p.assembly_hours as hours_per_unit,
        (c.processing + p.assembly_hours) * s.labor_hour_rate as labor
    from dbt_dev_staging.stg_products p
    left join components c on c.product_id = p.product_id
    left join dbt_dev_staging.stg_settings s on s.setting_id = 1
),
observed as (
    select *
    from dbt_dev_intermediate.int_product_bom_costs
    where valid_to is null
)
select
    coalesce(e.product_id, o.product_id) as product_id,
    o.is_cost_complete, o.part_count, o.covered_part_count,
    round(e.materials + e.labor, 2) as expected_cost,
    o.unit_manufacturing_cost as observed_cost,
    round(e.catalog_price - e.materials - e.labor, 2) as expected_margin,
    o.catalog_margin as observed_margin
from expected e
full outer join observed o on o.product_id = e.product_id
where e.product_id is null or o.product_id is null
   or o.is_cost_complete is not true
   or o.catalog_price is distinct from e.catalog_price
   or o.is_active is distinct from e.is_active
   or o.assembly_hours is distinct from e.assembly_hours
   or o.material_cost is distinct from e.materials
   or o.labor_hours_per_unit is distinct from e.hours_per_unit
   or o.labor_cost is distinct from round(e.labor, 2)
   or o.unit_manufacturing_cost is distinct from round(e.materials + e.labor, 2)
   or o.catalog_margin is distinct from round(e.catalog_price - e.materials - e.labor, 2)
order by 1;



select
    p.product_name, v.product_id, v.product_version_id,
    v.valid_from, v.valid_to, v.is_active, v.is_cost_complete,
    v.part_count, v.covered_part_count, v.catalog_price, v.material_cost,
    v.processing_hours, v.assembly_hours, v.labor_hours_per_unit,
    v.labor_hour_rate, v.labor_cost, v.unit_manufacturing_cost, v.catalog_margin
from dbt_dev_intermediate.int_product_bom_costs v
join dbt_dev_staging.stg_products p on p.product_id = v.product_id
where p.product_name = 'Biurko biurowe Classic 120'
order by v.product_id, v.valid_from;

-- 4. Investigate incomplete periods. Two initial captures may differ by milliseconds.
select product_id, valid_from, valid_to, product_version_id,
       part_count, covered_part_count, labor_hour_rate
from dbt_dev_intermediate.int_product_bom_costs
where not is_cost_complete
order by product_id, valid_from;
