select
    platnosc_id,
    zamowienie_id,
    metoda_id,
    kwota,
    data_utworzenia,
    data_zaksiegowania,
    status,
    id_transakcji,
    _loaded_at
from {{ source('raw', 'platnosci') }}
