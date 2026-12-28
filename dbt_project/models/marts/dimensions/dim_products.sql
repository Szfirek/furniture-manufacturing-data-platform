
with versions as (
    select
        s.dbt_scd_id::text as product_key,
        s.produkt_id as product_id,
        nullif(trim(s.nazwa), '') as product_name,
        nullif(trim(s.opis), '') as product_description,
        s.kategoria_id as category_id,
        c.category_name,
        s.cena_katalogowa::numeric(12, 2) as catalog_price,
        s.czas_montazu_rbh::numeric(12, 3) as assembly_hours,
        s.aktywny as is_active,
        s.dbt_valid_from as valid_from,
        s.dbt_valid_to as valid_to,
        s.dbt_valid_to is null as is_current,
        false as is_unknown
    from {{ ref('snp_products') }} s
    left join {{ ref('stg_categories') }} c on c.category_id = s.kategoria_id
)

select
    product_key, product_id, product_name, product_description,
    category_id, category_name, catalog_price, assembly_hours,
    is_active, valid_from, valid_to, is_current, is_unknown
from versions

union all


select
    '__UNKNOWN__' as product_key,
    null as product_id,
    'Brak wersji historycznej' as product_name,
    null as product_description,
    null as category_id,
    null as category_name,
    null as catalog_price,
    null as assembly_hours,
    null as is_active,
    null as valid_from,
    null as valid_to,
    false as is_current,
    true as is_unknown
