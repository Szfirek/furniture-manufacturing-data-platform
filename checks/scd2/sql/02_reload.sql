-- Simulate a reload with unchanged business values.
update __LAB__.produkty set _loaded_at = current_timestamp;
update __LAB__.czesci set _loaded_at = current_timestamp;
