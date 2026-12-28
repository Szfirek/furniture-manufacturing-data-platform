-- Separate test of the second tracked product attribute.
update __LAB__.produkty
set czas_montazu_rbh = 0.75,
    _loaded_at = current_timestamp,
    effective_at = '2026-07-02 00:00:00'
where produkt_id = 1;
