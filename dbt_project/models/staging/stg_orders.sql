select
    zamowienie_id,
    klient_id,
    adres_dostawy_id,
    data_zlozenia,
    wymagany_termin,
    planowany_termin,
    data_wysylki,
    rabat,
    koszt_wysylki,
    status,
    _loaded_at

from {{ source('raw', 'zamowienia') }}