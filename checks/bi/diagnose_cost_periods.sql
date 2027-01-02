with first_parts as (
    select czesc_id, min(dbt_valid_from) as first_seen
    from dbt_dev_snapshots.snp_parts
    group by czesc_id
),
by_product as (
    select b.product_id, count(*) as bom_parts, count(f.first_seen) as seen_parts,
           case when count(*) = count(f.first_seen) then max(f.first_seen) end as last_part_first_seen
    from dbt_dev_staging.stg_product_bom b
    left join first_parts f on f.czesc_id = b.part_id
    group by b.product_id
),
periods as (
    select c.product_id, min(c.valid_from) as first_product_period,
           min(c.valid_from) filter (where c.is_cost_complete) as first_complete_period,
           count(*) as versions, count(*) filter (where c.is_cost_complete) as complete_versions,
           count(distinct c.material_cost) filter (where c.is_cost_complete) as material_cost_levels
    from dbt_dev_intermediate.int_product_bom_costs c
    group by c.product_id
),
orders as (
    select product_id, min(order_date) as first_order, max(order_date) as last_order,
           count(distinct date_trunc('month', order_date)) filter (where matched_units > 0) as matched_months
    from dbt_dev_marts.rpt_order_production_costs
    group by product_id
)
select p.product_id, p.product_name, o.first_order, o.last_order,
       coalesce(o.matched_months, 0) as matched_months,
       v.first_product_period, b.last_part_first_seen, v.first_complete_period,
       b.bom_parts, b.seen_parts, v.versions, v.complete_versions, v.material_cost_levels,
       case
           when v.product_id is null then 'no_product_snapshot'
           when b.product_id is null then 'no_bom'
           when b.seen_parts < b.bom_parts then 'missing_part_snapshot'
           when v.complete_versions = 0 then 'check_cost_inputs'
           when v.first_product_period < b.last_part_first_seen
            and b.last_part_first_seen = v.first_complete_period then 'parts_observed_later'
           when v.first_product_period < v.first_complete_period then 'initial_incomplete_cost'
           else 'complete_from_start'
       end as initial_status
from dbt_dev_marts.rpt_product_catalog p
left join periods v on v.product_id = p.product_id
left join by_product b on b.product_id = p.product_id
left join orders o on o.product_id = p.product_id
order by matched_months desc, p.product_name;
