with versions as (
    select
        product_id,
        product_key,
        valid_from,
        valid_to,
        lead(product_key) over product_history as next_product_key,
        lead(valid_from) over product_history as next_valid_from
    from {{ ref('dim_products') }}
    where not is_unknown
    window product_history as (
        partition by product_id
        order by valid_from, product_key
    )
),

diagnostics as (
    select
        versions.*,
        case
            when valid_from is null then 'missing_start'
            when valid_to <= valid_from then 'invalid_interval'
            when next_valid_from is not null and valid_to is null then 'open_before_next'
            when valid_to > next_valid_from then 'overlap'
        end as issue
    from versions
)

select *
from diagnostics
where issue is not null
