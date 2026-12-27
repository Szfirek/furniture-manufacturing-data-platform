select
    ustawienie_id,
    stawka_rbh,
    max_rabat,
    dni_daleki_termin,
    _loaded_at
from {{ source('raw', 'ustawienia') }}
