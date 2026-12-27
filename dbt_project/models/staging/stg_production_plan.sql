select
    zlecenie_id as production_order_id,
    data as production_date,
    cast(przydzielone_rbh as numeric(12, 3)) as allocated_labor_hours,
    _loaded_at
from {{ source('raw', 'plan_produkcji') }}
