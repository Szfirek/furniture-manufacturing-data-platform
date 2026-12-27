select
    typ_czesci_id as part_type_id,
    nullif(trim(nazwa), '') as part_type_name,
    cast(rbh_na_sztuke as numeric(12, 3)) as labor_hours_per_unit,
    _loaded_at
from {{ source('raw', 'typy_czesci') }}
