select
    czesc_id,
    typ_czesci_id,
    nazwa,
    koszt_jednostkowy,
    _loaded_at
from {{ source('raw', 'czesci') }}
