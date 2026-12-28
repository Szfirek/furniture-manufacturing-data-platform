with source_keys as (
    select 'snp_products' as snapshot_name, produkt_id as entity_id from raw.produkty
    union all
    select 'snp_parts', czesc_id from raw.czesci
),
versions as (
    select 'snp_products' as snapshot_name, produkt_id as entity_id, dbt_valid_from, dbt_valid_to
    from dbt_dev_snapshots.snp_products
    union all
    select 'snp_parts', czesc_id, dbt_valid_from, dbt_valid_to from dbt_dev_snapshots.snp_parts
),
by_key as (
    select snapshot_name, entity_id, count(*) as n_versions,
           count(*) filter (where dbt_valid_to is null) as n_current,
           min(dbt_valid_from) as first_seen
    from versions
    group by snapshot_name, entity_id
)
select coalesce(r.snapshot_name, v.snapshot_name) as snapshot_name,
       count(r.entity_id) as raw_rows,
       coalesce(sum(v.n_versions), 0) as total_versions,
       coalesce(sum(v.n_current), 0) as current_versions,
       min(v.first_seen) as first_observation,
       count(*) filter (
           where (r.entity_id is not null and coalesce(v.n_current, 0) <> 1)
              or (r.entity_id is null and v.n_current > 0)
       ) as current_key_issues
from source_keys r
full outer join by_key v
  on r.snapshot_name = v.snapshot_name and r.entity_id = v.entity_id
group by coalesce(r.snapshot_name, v.snapshot_name)
order by snapshot_name;

with ordercoverage as (
    select i.zamowienie_id, i.produkt_id, o.data_zlozenia,
           count(s.dbt_scd_id) as matching_versions
    from raw.pozycje_zamowienia i
    join raw.zamowienia o on o.zamowienie_id = i.zamowienie_id
    left join dbt_dev_snapshots.snp_products s
      on s.produkt_id = i.produkt_id
     and s.dbt_valid_from <= o.data_zlozenia
     and (o.data_zlozenia < s.dbt_valid_to or s.dbt_valid_to is null)
    group by i.zamowienie_id, i.produkt_id, o.data_zlozenia
)
select count(*) as total_items,
       count(*) filter (where matching_versions = 0) as no_version_at_order_time,
       count(*) filter (where matching_versions = 1) as one_version_at_order_time,
       count(*) filter (where matching_versions > 1) as ambiguous_items
from ordercoverage;
