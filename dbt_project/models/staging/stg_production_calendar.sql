select
    data as production_date,
    cast(dostepne_rbh as numeric(12, 3)) as available_labor_hours,
    nullif(trim(uwagi), '') as notes,
    (dostepne_rbh > 0) as has_capacity,
    _loaded_at
from {{ source('raw', 'kalendarz_produkcji') }}
