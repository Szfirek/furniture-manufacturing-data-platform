select
    klient_id as customer_id,
    nullif(upper(trim(typ_klienta)), '') as customer_type,
    nullif(trim(imie), '') as first_name,
    nullif(trim(nazwisko), '') as last_name,
    nullif(trim(nazwa_firmy), '') as company_name,
    nullif(trim(nip), '') as tax_id,
    nullif(lower(trim(email)), '') as email,
    nullif(trim(telefon), '') as phone,
    data_rejestracji as registration_date,
    case upper(trim(typ_klienta))
        when 'F' then true
        when 'I' then false
        else null
    end as is_b2b_customer,
    _loaded_at
from {{ source('raw', 'klienci') }}
