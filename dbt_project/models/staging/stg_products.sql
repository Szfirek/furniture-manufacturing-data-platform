select
    produkt_id,
    kategoria_id,
    nazwa,
    opis,
    cena_katalogowa,
    czas_montazu_rbh,
    aktywny,
    _loaded_at

from {{ source('raw', 'produkty') }}