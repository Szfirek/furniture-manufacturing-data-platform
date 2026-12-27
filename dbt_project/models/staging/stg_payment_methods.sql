select
    metoda_id,
    nazwa,
    czy_odroczona,
    _loaded_at
from {{ source('raw', 'metody_platnosci') }}
