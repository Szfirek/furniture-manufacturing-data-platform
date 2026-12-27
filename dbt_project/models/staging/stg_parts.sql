select
    czesc_id as part_id,
    typ_czesci_id as part_type_id,
    nullif(trim(nazwa), '') as part_name,
    cast(koszt_jednostkowy as numeric(12, 2)) as unit_cost,
    _loaded_at
from {{ source('raw', 'czesci') }}
