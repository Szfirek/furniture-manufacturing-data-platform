-- Synthetic catalog. The extra effective_at is only for the business-time variant.
create table __LAB__.produkty (
    produkt_id integer primary key,
    nazwa varchar(100) not null,
    cena_katalogowa numeric(10,2) not null,
    czas_montazu_rbh numeric(6,2) not null,
    aktywny boolean not null,
    _loaded_at timestamp not null default current_timestamp,
    effective_at timestamp not null
);

create table __LAB__.czesci (
    czesc_id integer primary key,
    nazwa varchar(100) not null,
    koszt_jednostkowy numeric(10,2) not null,
    _loaded_at timestamp not null default current_timestamp,
    effective_at timestamp not null
);

insert into __LAB__.produkty
    (produkt_id, nazwa, cena_katalogowa, czas_montazu_rbh, aktywny, effective_at)
values
    (1, 'Biurko biurowe Classic 120', 599.00, 0.50, true, '2026-03-01 00:00:00'),
    (2, 'Biurko biurowe Office 160', 789.00, 0.65, true, '2026-03-01 00:00:00');

insert into __LAB__.czesci (czesc_id, nazwa, koszt_jednostkowy, effective_at)
values
    (1, 'Stelaż stalowy biurka 120-160', 110.00, '2026-03-01 00:00:00'),
    (2, 'Blat laminowany 120x60', 115.00, '2026-03-01 00:00:00');
