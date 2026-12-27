select
    metoda_id as payment_method_id,
    nullif(trim(nazwa), '') as payment_method_name,
    czy_odroczona as is_deferred_payment,
    _loaded_at
from {{ source('raw', 'metody_platnosci') }}
