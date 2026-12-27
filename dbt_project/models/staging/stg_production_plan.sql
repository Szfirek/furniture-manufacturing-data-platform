select
    zlecenie_id,
    data,
    przydzielone_rbh,
    _loaded_at
from {{ source('raw', 'plan_produkcji') }}
