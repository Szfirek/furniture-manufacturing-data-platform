select
    zamowienie_id as order_id,
    produkt_id as product_id,
    ilosc as quantity,
    cast(cena_jednostkowa as numeric(12, 2)) as unit_price,
    ilosc_z_magazynu as quantity_from_stock,
    ilosc_do_produkcji as quantity_to_produce,
    (ilosc_do_produkcji > 0) as requires_production,
    _loaded_at
from {{ source('raw', 'pozycje_zamowienia') }}
