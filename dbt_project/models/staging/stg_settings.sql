select
    cast(ustawienie_id as integer) as setting_id,
    cast(stawka_rbh as numeric(12, 2)) as labor_hour_rate,
    max_rabat as max_discount_rate,
    dni_daleki_termin as long_lead_time_days,
    _loaded_at
from {{ source('raw', 'ustawienia') }}
