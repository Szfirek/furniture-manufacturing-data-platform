select
    produkt_id as product_id,
    czesc_id as part_id,
    ilosc as quantity_per_product,
    _loaded_at
from {{ source('raw', 'sklad_produktu') }}
