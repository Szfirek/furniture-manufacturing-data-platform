select
    produkt_id as product_id,
    kategoria_id as category_id,
    nullif(trim(nazwa), '') as product_name,
    nullif(trim(opis), '') as product_description,
    cast(cena_katalogowa as numeric(12, 2)) as catalog_price,
    cast(czas_montazu_rbh as numeric(12, 3)) as assembly_hours,
    aktywny as is_active,
    _loaded_at
from {{ source('raw', 'produkty') }}
