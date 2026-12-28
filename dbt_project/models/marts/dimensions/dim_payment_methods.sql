select
    payment_method_id,
    payment_method_name,
    is_deferred_payment
from {{ ref('stg_payment_methods') }}
