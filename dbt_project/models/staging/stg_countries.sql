select
    kod_iso,
    nazwa,
    _loaded_at
from {{ source('raw', 'kraje') }}
