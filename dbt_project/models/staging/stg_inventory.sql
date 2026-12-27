select
    produkt_id,
    stan_fizyczny,
    zarezerwowane,
    dostepne,
    stan_minimalny,
    _loaded_at
from {{ source('raw', 'magazyn_produktow') }}
