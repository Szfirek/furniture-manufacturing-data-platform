select
    zamowienie_id as order_id,
    klient_id as customer_id,
    adres_dostawy_id as shipping_address_id,
    data_zlozenia as ordered_at,
    wymagany_termin as required_date,
    planowany_termin as planned_date,
    data_wysylki as shipped_date,
    rabat as discount_rate,
    cast(koszt_wysylki as numeric(12, 2)) as shipping_cost,
    nullif(upper(trim(status)), '') as order_status,
    (rabat > 0) as has_discount,
    (nullif(upper(trim(status)), '') = 'ANULOWANE') as is_cancelled,
    _loaded_at
from {{ source('raw', 'zamowienia') }}
