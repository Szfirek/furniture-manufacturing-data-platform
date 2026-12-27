select
    zlecenie_id,
    produkt_id,
    zamowienie_id,
    ilosc,
    koszt_jednostkowy,
    rbh_na_sztuke,
    wymagane_rbh,
    data_utworzenia,
    planowany_start,
    planowany_koniec,
    data_zakonczenia,
    status,
    _loaded_at
from {{ source('raw', 'zlecenia_produkcyjne') }}
