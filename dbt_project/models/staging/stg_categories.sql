select
    kategoria_id as category_id,
    nullif(trim(nazwa), '') as category_name,
    nullif(trim(opis), '') as category_description,
    aktywny as is_active,
    _loaded_at
from {{ source('raw', 'kategorie') }}
