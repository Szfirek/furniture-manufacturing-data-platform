
with product_versions as (
    select
        produkt_id as product_id,
        dbt_scd_id as product_version_id,
        cena_katalogowa as catalog_price,
        czas_montazu_rbh as assembly_hours,
        aktywny as is_active,
        dbt_valid_from as valid_from,
        dbt_valid_to as valid_to
    from {{ ref('snp_products') }}
),

part_versions as (
    select
        czesc_id as part_id,
        typ_czesci_id as part_type_id,
        koszt_jednostkowy as unit_cost,
        dbt_valid_from as valid_from,
        dbt_valid_to as valid_to
    from {{ ref('snp_parts') }}
),

bom as (
    select product_id, part_id, quantity_per_product
    from {{ ref('stg_product_bom') }}
),


boundaries as (
    select product_id, valid_from as changed_at from product_versions
    union
    select product_id, valid_to from product_versions where valid_to is not null
    union
    select b.product_id, v.valid_from
    from bom b
    join part_versions v on v.part_id = b.part_id
    union
    select b.product_id, v.valid_to
    from bom b
    join part_versions v on v.part_id = b.part_id
    where v.valid_to is not null
),

periods as (
    select
        product_id,
        changed_at as valid_from,
        lead(changed_at) over (
            partition by product_id order by changed_at
        ) as valid_to
    from boundaries
),

product_periods as (
    select
        i.product_id,
        i.valid_from,
        i.valid_to,
        case when count(*) = 1 then min(p.product_version_id) end as product_version_id,
        case when count(*) = 1 then min(p.catalog_price) end as catalog_price,
        case when count(*) = 1 then min(p.assembly_hours) end as assembly_hours,
        case when count(*) = 1 then bool_or(p.is_active) end as is_active
    from periods i
    join product_versions p
      on p.product_id = i.product_id
     and p.valid_from <= i.valid_from
     and (i.valid_from < p.valid_to or p.valid_to is null)
    group by i.product_id, i.valid_from, i.valid_to
),

component_totals as (
    select
        p.product_id,
        p.valid_from,
        count(distinct b.part_id) as part_count,
        count(b.part_id) as joined_part_rows,
        count(distinct case
            when b.quantity_per_product > 0
             and v.unit_cost is not null
             and t.labor_hours_per_unit is not null
            then b.part_id
        end) as covered_part_count,
        sum(b.quantity_per_product * v.unit_cost) as materials,
        sum(b.quantity_per_product * t.labor_hours_per_unit) as processing
    from product_periods p
    left join bom b on b.product_id = p.product_id
    left join part_versions v
      on v.part_id = b.part_id
     and v.valid_from <= p.valid_from
     and (p.valid_from < v.valid_to or v.valid_to is null)
    left join {{ ref('stg_part_types') }} t on t.part_type_id = v.part_type_id
    group by p.product_id, p.valid_from
),

cost_inputs as (
    select
        p.*,
        s.labor_hour_rate,
        c.part_count,
        c.covered_part_count,
        c.materials,
        c.processing,
        (
            p.product_version_id is not null
            and p.catalog_price is not null
            and p.assembly_hours is not null
            and s.labor_hour_rate is not null
            and c.part_count > 0
            and c.covered_part_count = c.part_count
            and c.joined_part_rows = c.part_count
        ) as is_cost_complete
    from product_periods p
    join component_totals c
      on c.product_id = p.product_id and c.valid_from = p.valid_from
    left join {{ ref('stg_settings') }} s on s.setting_id = 1
),

unit_costs as (
    select
        product_id,
        product_version_id,
        valid_from,
        valid_to,
        is_active,
        catalog_price,
        assembly_hours,
        labor_hour_rate,
        part_count,
        covered_part_count,
        is_cost_complete,
        case when is_cost_complete then materials end as material_cost,
        case when is_cost_complete then processing end as processing_hours,
        case when is_cost_complete then processing + assembly_hours end as labor_hours_per_unit
    from cost_inputs
)

select
    product_id,
    product_version_id,
    valid_from,
    valid_to,
    is_active,
    is_cost_complete,
    part_count,
    covered_part_count,
    catalog_price,
    material_cost,
    processing_hours,
    assembly_hours,
    labor_hours_per_unit,
    labor_hour_rate,
    round(labor_hours_per_unit * labor_hour_rate, 2) as labor_cost,
    round(material_cost + labor_hours_per_unit * labor_hour_rate, 2) as unit_manufacturing_cost,
    round(catalog_price - material_cost - labor_hours_per_unit * labor_hour_rate, 2) as catalog_margin
from unit_costs
