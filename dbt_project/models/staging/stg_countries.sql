select
    nullif(upper(trim(kod_iso)), '') as country_code,
    nullif(trim(nazwa), '') as country_name,
    _loaded_at
from {{ source('raw', 'kraje') }}
