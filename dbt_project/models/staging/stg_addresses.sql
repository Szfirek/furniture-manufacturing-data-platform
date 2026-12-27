select
    adres_id as address_id,
    klient_id as customer_id,
    nullif(trim(ulica), '') as street,
    nullif(trim(kod_pocztowy), '') as postal_code,
    nullif(trim(miasto), '') as city,
    nullif(upper(trim(kod_iso)), '') as country_code,
    czy_glowny as is_primary_address,
    _loaded_at
from {{ source('raw', 'adresy') }}
