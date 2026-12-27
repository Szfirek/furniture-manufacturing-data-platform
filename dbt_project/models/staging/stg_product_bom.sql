select
    produkt_id,
    czesc_id,
    ilosc,
    _loaded_at
from {{ source('raw', 'sklad_produktu') }}
