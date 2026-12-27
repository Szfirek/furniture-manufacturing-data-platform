select
    produkt_id as product_id,
    stan_fizyczny as stock_on_hand,
    zarezerwowane as reserved_quantity,
    dostepne as available_quantity,
    stan_minimalny as minimum_stock,
    (dostepne < stan_minimalny) as is_below_minimum,
    _loaded_at
from {{ source('raw', 'magazyn_produktow') }}
