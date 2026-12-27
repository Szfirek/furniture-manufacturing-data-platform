select
    kategoria_id,
    nazwa,
    opis,
    aktywny,
    _loaded_at
from {{ source('raw', 'kategorie') }}
