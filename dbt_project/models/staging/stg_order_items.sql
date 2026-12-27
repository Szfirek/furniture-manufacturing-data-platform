select
    zamowienie_id,
    produkt_id,
    ilosc,
    cena_jednostkowa,
    ilosc_z_magazynu,
    ilosc_do_produkcji,
    _loaded_at

from {{ source('raw', 'pozycje_zamowienia') }}