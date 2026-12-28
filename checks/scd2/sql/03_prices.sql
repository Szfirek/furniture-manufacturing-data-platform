-- The simulated price update happens at the end of 2026-04-01.
update __LAB__.produkty
set cena_katalogowa = 649.00,
    _loaded_at = current_timestamp,
    effective_at = '2026-04-02 00:00:00'
where produkt_id = 1;

update __LAB__.czesci
set koszt_jednostkowy = 121.00,
    _loaded_at = current_timestamp,
    effective_at = '2026-04-02 00:00:00'
where czesc_id = 1;
