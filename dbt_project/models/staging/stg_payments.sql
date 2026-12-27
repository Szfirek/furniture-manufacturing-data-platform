select
    platnosc_id as payment_id,
    zamowienie_id as order_id,
    metoda_id as payment_method_id,
    cast(kwota as numeric(12, 2)) as amount,
    data_utworzenia as created_at,
    data_zaksiegowania as posted_at,
    nullif(upper(trim(status)), '') as payment_status,
    id_transakcji as transaction_id,
    (nullif(upper(trim(status)), '') = 'ZAKSIEGOWANA') as is_posted,
    (nullif(upper(trim(status)), '') = 'ODRZUCONA') as is_rejected,
    _loaded_at
from {{ source('raw', 'platnosci') }}
