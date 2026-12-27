select
    zlecenie_id as production_order_id,
    produkt_id as product_id,
    zamowienie_id as order_id,
    ilosc as quantity,
    cast(koszt_jednostkowy as numeric(12, 2)) as unit_cost,
    cast(rbh_na_sztuke as numeric(12, 3)) as labor_hours_per_unit,
    cast(wymagane_rbh as numeric(12, 3)) as required_labor_hours,
    data_utworzenia as created_at,
    planowany_start as planned_start_date,
    planowany_koniec as planned_end_date,
    data_zakonczenia as completion_date,
    nullif(upper(trim(status)), '') as production_status,
    (zamowienie_id is null) as is_make_to_stock,
    _loaded_at
from {{ source('raw', 'zlecenia_produkcyjne') }}
