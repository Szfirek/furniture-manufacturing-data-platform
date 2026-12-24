CREATE SCHEMA IF NOT EXISTS raw;

CREATE TABLE IF NOT EXISTS raw.etl_watermarks (
    table_name        TEXT PRIMARY KEY,
    last_sync_version BIGINT,
    last_run_at       TIMESTAMP NOT NULL,
    rows_upserted     INTEGER NOT NULL DEFAULT 0,
    rows_deleted      INTEGER NOT NULL DEFAULT 0
);

-- Kategorie

CREATE TABLE IF NOT EXISTS raw.kategorie (
    kategoria_id    INTEGER NOT NULL,
    nazwa           VARCHAR(60) NOT NULL,
    opis            VARCHAR(300) NULL,
    aktywny         BOOLEAN NOT NULL,
    CONSTRAINT pk_kategorie PRIMARY KEY (kategoria_id),
    _loaded_at TIMESTAMP NOT NULL DEFAULT NOW()
    );

-- Ustawienia 

CREATE TABLE IF NOT EXISTS raw.ustawienia (
    ustawienie_id    smallint      NOT NULL ,
    stawka_rbh       numeric(8,2) NOT NULL,
    max_rabat        numeric(4,3) NOT NULL ,
    dni_daleki_termin integer          NOT NULL ,
    _loaded_at TIMESTAMP NOT NULL DEFAULT NOW(), 
    CONSTRAINT pk_ustawienia PRIMARY KEY (ustawienie_id)
    
);


-- PlanProdukcji
-- Przydział roboczogodzin zlecenia do konkretnych dni.
CREATE TABLE IF NOT EXISTS raw.plan_produkcji (
    zlecenie_id      INTEGER          NOT NULL,
    data            date         NOT NULL,
    przydzielone_rbh numeric(6,2) NOT NULL,
    _loaded_at TIMESTAMP NOT NULL DEFAULT NOW(),

    CONSTRAINT PK_PlanProdukcji PRIMARY KEY (zlecenie_id, data)
);

-- TypyCzesci
-- Słownik typów części z czasem obróbki jednej sztuki.

CREATE TABLE IF NOT EXISTS raw.typy_czesci (
    typ_czesci_id  INTEGER NOT NULL,
    nazwa        VARCHAR(50) NOT NULL,
    rbh_na_sztuke  NUMERIC(6,3) NOT NULL,
    _loaded_at      TIMESTAMP NOT NULL DEFAULT NOW(),
    CONSTRAINT PK_TypyCzesci PRIMARY KEY (typ_czesci_id)
    
);

-- Czesci
-- Części, z których składane są produkty. Wszystkie części liczone są w sztukach.

CREATE TABLE IF NOT EXISTS raw.czesci (
    czesc_id          INTEGER NOT NULL,
    typ_czesci_id      INTEGER           NOT NULL,
    nazwa            VARCHAR(100) NOT NULL,
    koszt_jednostkowy NUMERIC(10,2) NOT NULL,
    _loaded_at      TIMESTAMP NOT NULL DEFAULT NOW(),
    CONSTRAINT PK_Czesci PRIMARY KEY (czesc_id)
    
);

-- Produkty
-- Katalog wyrobów oferowanych klientom. Każdy produkt należy do dokładnie jednej kategorii.
CREATE TABLE IF NOT EXISTS raw.produkty (
    produkt_id       integer NOT NULL,
    kategoria_id     integer           NOT NULL,
    nazwa           varchar(100) NOT NULL,
    opis            varchar(500) NULL,
    cena_katalogowa  numeric(10,2) NOT NULL,
    czas_montazu_rbh  numeric(6,2)  NOT NULL ,
    aktywny         BOOLEAN           NOT NULL ,
    _loaded_at      TIMESTAMP NOT NULL  DEFAULT NOW(),
    CONSTRAINT PK_Produkty PRIMARY KEY (produkt_id)
    
);

-- SkladProduktu
-- Receptura (BOM): z jakich części i w ilu sztukach składa się produkt.
CREATE TABLE IF NOT EXISTS raw.sklad_produktu (
    produkt_id integer NOT NULL,
    czesc_id   integer NOT NULL,
    ilosc     integer NOT NULL,
    _loaded_at      TIMESTAMP NOT NULL  DEFAULT NOW(),    
    CONSTRAINT PK_SkladProduktu PRIMARY KEY (produkt_id, czesc_id)
    
);

-- MagazynProduktow
-- Bieżący stan magazynu wyrobów gotowych (relacja 1:1 z Produkty).
CREATE TABLE IF NOT EXISTS raw.magazyn_produktow (
    produkt_id     int NOT NULL,
    stan_fizyczny  int NOT NULL ,
    zarezerwowane int NOT NULL ,
    dostepne INTEGER,,
    stan_minimalny int NOT NULL ,
    _loaded_at      TIMESTAMP NOT NULL  DEFAULT NOW(),    
    CONSTRAINT PK_MagazynProduktow PRIMARY KEY (produkt_id)
    
);


-- Kraje
-- Słownik krajów używanych w adresach.
CREATE TABLE IF NOT EXISTS raw.kraje (
    kod_iso  char(2)      NOT NULL,
    nazwa   varchar(60) NOT NULL,
    _loaded_at      TIMESTAMP NOT NULL  DEFAULT NOW(),    
    CONSTRAINT PK_Kraje PRIMARY KEY (kod_iso)
);

-- Klienci
-- Klienci indywidualni i firmy w jednej tabeli.
CREATE TABLE IF NOT EXISTS raw.klienci (
    klient_id        integer NOT NULL,
    typ_klienta      char(1)       NOT NULL,          -- I = indywidualny, F = firma
    imie            varchar(50)  NULL,
    nazwisko        varchar(80)  NULL,
    nazwa_firmy      varchar(150) NULL,
    nip             char(10)      NULL,
    email           varchar(150) NOT NULL,
    telefon         varchar(20)   NULL,
    data_rejestracji date          NOT NULL ,
    _loaded_at      TIMESTAMP NOT NULL  DEFAULT NOW(),    
    CONSTRAINT PK_Klienci PRIMARY KEY (klient_id)
    
);


-- Adresy
-- Adresy klientów (klient może mieć kilka, jeden z nich jest główny).
CREATE TABLE IF NOT EXISTS raw.adresy (
    adres_id     integer NOT NULL,
    klient_id    integer           NOT NULL,
    ulica       varchar(100) NOT NULL,
    kod_pocztowy varchar(10)   NOT NULL,
    miasto      varchar(60)  NOT NULL,
    kod_iso      char(2)       NOT NULL ,
    czy_glowny   BOOLEAN           NOT NULL ,
    _loaded_at      TIMESTAMP NOT NULL  DEFAULT NOW(),    
    CONSTRAINT PK_Adresy PRIMARY KEY (adres_id)
    
);


-- MetodyPlatnosci
-- Słownik metod płatności.
CREATE TABLE IF NOT EXISTS raw.metody_platnosci (
    metoda_id      integer NOT NULL,
    nazwa         varchar(30) NOT NULL,
    czy_odroczona  BOOLEAN          NOT NULL ,
    _loaded_at      TIMESTAMP NOT NULL  DEFAULT NOW(),    
    CONSTRAINT PK_MetodyPlatnosci PRIMARY KEY (metoda_id)
);

-- Zamowienia
-- Nagłówek zamówienia.
CREATE TABLE IF NOT EXISTS raw.zamowienia (
    zamowienie_id    integer NOT NULL,
    klient_id       integer           NOT NULL,
    adres_dostawy_id  integer           NOT NULL,
    data_zlozenia    timestamp(0)  NOT NULL ,
    wymagany_termin  date          NULL,
    planowany_termin date          NULL,
    data_wysylki     date          NULL,
    rabat           numeric(4,3)  NOT NULL ,
    koszt_wysylki    numeric(8,2)  NOT NULL ,
    status          varchar(20)   NOT NULL ,
    _loaded_at      TIMESTAMP NOT NULL  DEFAULT NOW(),    
    CONSTRAINT PK_Zamowienia PRIMARY KEY (zamowienie_id)
);


-- PozycjeZamowienia
-- Produkty w zamówieniu.
CREATE TABLE IF NOT EXISTS raw.pozycje_zamowienia (
    zamowienie_id     integer           NOT NULL,
    produkt_id        integer           NOT NULL,
    ilosc            integer           NOT NULL,
    cena_jednostkowa  numeric(10,2) NOT NULL,
    ilosc_z_magazynu   integer           NOT NULL ,
    ilosc_do_produkcji integer           NOT NULL ,
    _loaded_at      TIMESTAMP NOT NULL  DEFAULT NOW(),    
    CONSTRAINT PK_PozycjeZamowienia PRIMARY KEY (zamowienie_id, produkt_id)
);


-- Platnosci
-- Płatności z zewnętrznego systemu płatności.
CREATE TABLE IF NOT EXISTS raw.platnosci (
    platnosc_id        integer NOT NULL,
    zamowienie_id      integer           NOT NULL,
    metoda_id          integer           NOT NULL,
    kwota             numeric(12,2) NOT NULL,
    data_utworzenia    timestamp(0)  NOT NULL ,
    data_zaksiegowania timestamp(0)  NULL,
    status            varchar(20)   NOT NULL,
    id_transakcji      varchar(64)   NOT NULL,
    _loaded_at      TIMESTAMP NOT NULL  DEFAULT NOW(),    
    CONSTRAINT PK_Platnosci PRIMARY KEY (platnosc_id)
);

CREATE TABLE IF NOT EXISTS raw.kalendarz_produkcji (
    data        date          NOT NULL,
    dostepne_rbh numeric(6,2)  NOT NULL,
    uwagi       varchar(100) NULL,
    _loaded_at      TIMESTAMP NOT NULL  DEFAULT NOW(),    
    CONSTRAINT PK_KalendarzProdukcji PRIMARY KEY (data)
);

-- ZleceniaProdukcyjne
-- Zlecenie wytworzenia określonej liczby sztuk jednego produktu – dla konkretnej pozycji zamówienia albo na magazyn.
CREATE TABLE IF NOT EXISTS raw.zlecenia_produkcyjne (
    zlecenie_id       integer NOT NULL,
    produkt_id        integer           NOT NULL,
    zamowienie_id     integer           NULL,
    ilosc            integer           NOT NULL,
    koszt_jednostkowy numeric(10,2) NOT NULL,
    rbh_na_sztuke      numeric(8,3)  NOT NULL,
    wymagane_rbh      numeric(12,3),
    data_utworzenia   TIMESTAMP(0) NOT NULL ,
    planowany_start   date          NULL,
    planowany_koniec  date          NULL,
    data_zakonczenia  date          NULL,
    status           varchar(20)  NOT NULL ,
    _loaded_at      TIMESTAMP NOT NULL  DEFAULT NOW(),    
    CONSTRAINT PK_ZleceniaProdukcyjne PRIMARY KEY (zlecenie_id)
    
);