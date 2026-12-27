select
    data,
    dostepne_rbh,
    uwagi,
    _loaded_at
from {{ source('raw', 'kalendarz_produkcji') }}
