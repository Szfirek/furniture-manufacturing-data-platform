select
    klient_id,
    typ_klienta,
    imie,
    nazwisko,
    nazwa_firmy,
    nip,
    email,
    telefon,
    data_rejestracji,
    _loaded_at

from {{ source('raw', 'klienci') }}