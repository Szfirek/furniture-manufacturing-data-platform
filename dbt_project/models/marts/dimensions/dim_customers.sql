
with primary_addresses as (
    select
        customer_id,
        count(*) as primary_address_count,
        case when count(*) = 1 then min(address_id) end as primary_address_id
    from {{ ref('stg_addresses') }}
    where is_primary_address
    group by customer_id
)

select
    c.customer_id,
    c.customer_type,
    c.is_b2b_customer,
    case
        when c.customer_type = 'F' then c.company_name
        when c.customer_type = 'I' then nullif(trim(concat_ws(' ', c.first_name, c.last_name)), '')
    end as customer_name,
    c.registration_date,
    coalesce(p.primary_address_count, 0) as primary_address_count,
    p.primary_address_id,
    a.city as primary_city,
    a.country_code as primary_country_code,
    k.country_name as primary_country_name
from {{ ref('stg_customers') }} c
left join primary_addresses p on p.customer_id = c.customer_id
left join {{ ref('stg_addresses') }} a
  on a.address_id = p.primary_address_id and a.customer_id = c.customer_id
left join {{ ref('stg_countries') }} k on k.country_code = a.country_code
