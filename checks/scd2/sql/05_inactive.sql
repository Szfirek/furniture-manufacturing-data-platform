-- An inactive product remains in the source and still has a current version.
update __LAB__.produkty
set aktywny = false,
    _loaded_at = current_timestamp,
    effective_at = '2026-10-02 00:00:00'
where produkt_id = 1;
