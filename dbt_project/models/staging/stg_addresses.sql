select
    adres_id,
    klient_id,
    ulica,
    kod_pocztowy,
    miasto,
    kod_iso,
    czy_glowny,
    _loaded_at
from {{ source('raw', 'adresy') }}
