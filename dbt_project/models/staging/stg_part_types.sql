select
    typ_czesci_id,
    nazwa,
    rbh_na_sztuke,
    _loaded_at
from {{ source('raw', 'typy_czesci') }}
