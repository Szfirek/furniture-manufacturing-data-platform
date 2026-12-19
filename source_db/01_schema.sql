-- Ustawienia
-- Parametry globalne firmy. Tabela ma zawsze dokladnie jeden wiersz.
CREATE TABLE Ustawienia (
    UstawienieID    tinyint      NOT NULL DEFAULT 1,
    StawkaRbh       decimal(8,2) NOT NULL,
    MaxRabat        decimal(4,3) NOT NULL DEFAULT 0.300,
    DniDalekiTermin int          NOT NULL DEFAULT 30,
    CONSTRAINT PK_Ustawienia PRIMARY KEY (UstawienieID),
    CONSTRAINT CK_Ustawienia_JedenWiersz CHECK (UstawienieID = 1),
    CONSTRAINT CK_Ustawienia_Stawka CHECK (StawkaRbh > 0),
    CONSTRAINT CK_Ustawienia_MaxRabat CHECK (MaxRabat BETWEEN 0 AND 1),
    CONSTRAINT CK_Ustawienia_DniDaleki CHECK (DniDalekiTermin > 0)
);

-- Kategorie
-- Grupy produktow, podstawa raportow „dla grup produktów”.
CREATE TABLE Kategorie (
    KategoriaID int IDENTITY(1,1) NOT NULL,
    Nazwa       nvarchar(60)  NOT NULL,
    Opis        nvarchar(300) NULL,
    Aktywny     bit           NOT NULL DEFAULT 1,
    CONSTRAINT PK_Kategorie PRIMARY KEY (KategoriaID),
    CONSTRAINT UQ_Kategorie_Nazwa UNIQUE (Nazwa)
);

-- TypyCzesci
-- Słownik typów części z czasem obróbki jednej sztuki.
CREATE TABLE TypyCzesci (
    TypCzesciID  int IDENTITY(1,1) NOT NULL,
    Nazwa        nvarchar(50) NOT NULL,
    RbhNaSztuke  decimal(6,3) NOT NULL,
    CONSTRAINT PK_TypyCzesci PRIMARY KEY (TypCzesciID),
    CONSTRAINT UQ_TypyCzesci_Nazwa UNIQUE (Nazwa),
    CONSTRAINT CK_TypyCzesci_Rbh CHECK (RbhNaSztuke >= 0)
);

-- Czesci
-- Części, z których składane są produkty. Wszystkie części liczone są w sztukach.
CREATE TABLE Czesci (
    CzescID          int IDENTITY(1,1) NOT NULL,
    TypCzesciID      int           NOT NULL,
    Nazwa            nvarchar(100) NOT NULL,
    KosztJednostkowy decimal(10,2) NOT NULL,
    CONSTRAINT PK_Czesci PRIMARY KEY (CzescID),
    CONSTRAINT UQ_Czesci_Nazwa UNIQUE (Nazwa),
    CONSTRAINT FK_Czesci_TypyCzesci FOREIGN KEY (TypCzesciID) REFERENCES TypyCzesci(TypCzesciID),
    CONSTRAINT CK_Czesci_Koszt CHECK (KosztJednostkowy >= 0)
);

-- Produkty
-- Katalog wyrobów oferowanych klientom. Każdy produkt należy do dokładnie jednej kategorii.
CREATE TABLE Produkty (
    ProduktID       int IDENTITY(1,1) NOT NULL,
    KategoriaID     int           NOT NULL,
    Nazwa           nvarchar(100) NOT NULL,
    Opis            nvarchar(500) NULL,
    CenaKatalogowa  decimal(10,2) NOT NULL,
    CzasMontazuRbh  decimal(6,2)  NOT NULL DEFAULT 0,
    Aktywny         bit           NOT NULL DEFAULT 1,
    CONSTRAINT PK_Produkty PRIMARY KEY (ProduktID),
    CONSTRAINT UQ_Produkty_Nazwa UNIQUE (Nazwa),
    CONSTRAINT FK_Produkty_Kategorie FOREIGN KEY (KategoriaID) REFERENCES Kategorie(KategoriaID),
    CONSTRAINT CK_Produkty_Cena CHECK (CenaKatalogowa > 0),
    CONSTRAINT CK_Produkty_Montaz CHECK (CzasMontazuRbh >= 0)
);

-- SkladProduktu
-- Receptura (BOM): z jakich części i w ilu sztukach składa się produkt.
CREATE TABLE SkladProduktu (
    ProduktID int NOT NULL,
    CzescID   int NOT NULL,
    Ilosc     int NOT NULL,
    CONSTRAINT PK_SkladProduktu PRIMARY KEY (ProduktID, CzescID),
    CONSTRAINT FK_SkladProduktu_Produkty FOREIGN KEY (ProduktID) REFERENCES Produkty(ProduktID),
    CONSTRAINT FK_SkladProduktu_Czesci FOREIGN KEY (CzescID) REFERENCES Czesci(CzescID),
    CONSTRAINT CK_SkladProduktu_Ilosc CHECK (Ilosc > 0)
);

-- MagazynProduktow
-- Bieżący stan magazynu wyrobów gotowych (relacja 1:1 z Produkty).
CREATE TABLE MagazynProduktow (
    ProduktID     int NOT NULL,
    StanFizyczny  int NOT NULL DEFAULT 0,
    Zarezerwowane int NOT NULL DEFAULT 0,
    Dostepne      AS (StanFizyczny - Zarezerwowane) PERSISTED,
    StanMinimalny int NOT NULL DEFAULT 0,
    CONSTRAINT PK_MagazynProduktow PRIMARY KEY (ProduktID),
    CONSTRAINT FK_MagazynProduktow_Produkty FOREIGN KEY (ProduktID) REFERENCES Produkty(ProduktID),
    CONSTRAINT CK_MagazynProduktow_Stany CHECK (StanFizyczny >= 0 AND Zarezerwowane >= 0
                                                AND Zarezerwowane <= StanFizyczny),
    CONSTRAINT CK_MagazynProduktow_Minimum CHECK (StanMinimalny >= 0)
);

-- Kraje
-- Słownik krajów używanych w adresach.
CREATE TABLE Kraje (
    KodISO  char(2)      NOT NULL,
    Nazwa   nvarchar(60) NOT NULL,
    CONSTRAINT PK_Kraje PRIMARY KEY (KodISO),
    CONSTRAINT UQ_Kraje_Nazwa UNIQUE (Nazwa)
);

-- Klienci
-- Klienci indywidualni i firmy w jednej tabeli.
CREATE TABLE Klienci (
    KlientID        int IDENTITY(1,1) NOT NULL,
    TypKlienta      char(1)       NOT NULL,          -- I = indywidualny, F = firma
    Imie            nvarchar(50)  NULL,
    Nazwisko        nvarchar(80)  NULL,
    NazwaFirmy      nvarchar(150) NULL,
    NIP             char(10)      NULL,
    Email           nvarchar(150) NOT NULL,
    Telefon         varchar(20)   NULL,
    DataRejestracji date          NOT NULL DEFAULT CAST(GETDATE() AS date),
    CONSTRAINT PK_Klienci PRIMARY KEY (KlientID),
    CONSTRAINT UQ_Klienci_Email UNIQUE (Email),
    CONSTRAINT CK_Klienci_Typ CHECK (TypKlienta IN ('I', 'F')),
    CONSTRAINT CK_Klienci_DaneTypu CHECK (
        (TypKlienta = 'I' AND Imie IS NOT NULL AND Nazwisko IS NOT NULL
                          AND NazwaFirmy IS NULL AND NIP IS NULL)
     OR (TypKlienta = 'F' AND NazwaFirmy IS NOT NULL)),
    CONSTRAINT CK_Klienci_NIP CHECK (NIP IS NULL OR NIP NOT LIKE '%[^0-9]%')
);
CREATE UNIQUE INDEX UX_Klienci_NIP ON Klienci(NIP) WHERE NIP IS NOT NULL;

-- Adresy
-- Adresy klientów (klient może mieć kilka, jeden z nich jest główny).
CREATE TABLE Adresy (
    AdresID     int IDENTITY(1,1) NOT NULL,
    KlientID    int           NOT NULL,
    Ulica       nvarchar(100) NOT NULL,
    KodPocztowy varchar(10)   NOT NULL,
    Miasto      nvarchar(60)  NOT NULL,
    KodISO      char(2)       NOT NULL DEFAULT 'PL',
    CzyGlowny   bit           NOT NULL DEFAULT 0,
    CONSTRAINT PK_Adresy PRIMARY KEY (AdresID),
    CONSTRAINT UQ_Adresy_AdresKlient UNIQUE (AdresID, KlientID),
    CONSTRAINT FK_Adresy_Klienci FOREIGN KEY (KlientID) REFERENCES Klienci(KlientID),
    CONSTRAINT FK_Adresy_Kraje FOREIGN KEY (KodISO) REFERENCES Kraje(KodISO)
);
CREATE UNIQUE INDEX UX_Adresy_Glowny ON Adresy(KlientID) WHERE CzyGlowny = 1;

-- MetodyPlatnosci
-- Słownik metod płatności.
CREATE TABLE MetodyPlatnosci (
    MetodaID      int IDENTITY(1,1) NOT NULL,
    Nazwa         nvarchar(30) NOT NULL,
    CzyOdroczona  bit          NOT NULL DEFAULT 0,
    CONSTRAINT PK_MetodyPlatnosci PRIMARY KEY (MetodaID),
    CONSTRAINT UQ_MetodyPlatnosci_Nazwa UNIQUE (Nazwa)
);

-- Zamowienia
-- Nagłówek zamówienia.
CREATE TABLE Zamowienia (
    ZamowienieID    int IDENTITY(1,1) NOT NULL,
    KlientID        int           NOT NULL,
    AdresDostawyID  int           NOT NULL,
    DataZlozenia    datetime2(0)  NOT NULL DEFAULT SYSDATETIME(),
    WymaganyTermin  date          NULL,
    PlanowanyTermin date          NULL,
    DataWysylki     date          NULL,
    Rabat           decimal(4,3)  NOT NULL DEFAULT 0,
    KosztWysylki    decimal(8,2)  NOT NULL DEFAULT 0,
    Status          varchar(20)   NOT NULL DEFAULT 'NOWE',
    CONSTRAINT PK_Zamowienia PRIMARY KEY (ZamowienieID),
    CONSTRAINT FK_Zamowienia_Klienci FOREIGN KEY (KlientID) REFERENCES Klienci(KlientID),
    CONSTRAINT FK_Zamowienia_Adresy FOREIGN KEY (AdresDostawyID, KlientID)
        REFERENCES Adresy(AdresID, KlientID),
    CONSTRAINT CK_Zamowienia_Rabat CHECK (Rabat BETWEEN 0 AND 0.5),
    CONSTRAINT CK_Zamowienia_Wysylka CHECK (KosztWysylki >= 0),
    CONSTRAINT CK_Zamowienia_Status CHECK (Status IN
        ('NOWE', 'OPLACONE', 'W_PRODUKCJI', 'GOTOWE_DO_WYSYLKI', 'WYSLANE', 'ANULOWANE')),
    CONSTRAINT CK_Zamowienia_Termin CHECK (
        WymaganyTermin IS NULL OR WymaganyTermin >= CAST(DataZlozenia AS date)),
    CONSTRAINT CK_Zamowienia_Wyslane CHECK (
        (Status = 'WYSLANE' AND DataWysylki IS NOT NULL) OR
        (Status <> 'WYSLANE' AND DataWysylki IS NULL))
);

-- PozycjeZamowienia
-- Produkty w zamówieniu.
CREATE TABLE PozycjeZamowienia (
    ZamowienieID     int           NOT NULL,
    ProduktID        int           NOT NULL,
    Ilosc            int           NOT NULL,
    CenaJednostkowa  decimal(10,2) NOT NULL,
    IloscZMagazynu   int           NOT NULL DEFAULT 0,
    IloscDoProdukcji int           NOT NULL DEFAULT 0,
    CONSTRAINT PK_PozycjeZamowienia PRIMARY KEY (ZamowienieID, ProduktID),
    CONSTRAINT FK_PozycjeZamowienia_Zamowienia FOREIGN KEY (ZamowienieID)
        REFERENCES Zamowienia(ZamowienieID) ON DELETE CASCADE,
    CONSTRAINT FK_PozycjeZamowienia_Produkty FOREIGN KEY (ProduktID) REFERENCES Produkty(ProduktID),
    CONSTRAINT CK_PozycjeZamowienia_Ilosc CHECK (Ilosc > 0),
    CONSTRAINT CK_PozycjeZamowienia_Cena CHECK (CenaJednostkowa >= 0),
    CONSTRAINT CK_PozycjeZamowienia_Podzial CHECK (IloscZMagazynu >= 0 AND IloscDoProdukcji >= 0
                                                   AND IloscZMagazynu + IloscDoProdukcji = Ilosc)
);

-- Platnosci
-- Płatności z zewnętrznego systemu płatności.
CREATE TABLE Platnosci (
    PlatnoscID        int IDENTITY(1,1) NOT NULL,
    ZamowienieID      int           NOT NULL,
    MetodaID          int           NOT NULL,
    Kwota             decimal(12,2) NOT NULL,
    DataUtworzenia    datetime2(0)  NOT NULL DEFAULT SYSDATETIME(),
    DataZaksiegowania datetime2(0)  NULL,
    Status            varchar(20)   NOT NULL DEFAULT 'OCZEKUJACA',
    IdTransakcji      varchar(64)   NOT NULL,
    CONSTRAINT PK_Platnosci PRIMARY KEY (PlatnoscID),
    CONSTRAINT UQ_Platnosci_IdTransakcji UNIQUE (IdTransakcji),
    CONSTRAINT FK_Platnosci_Zamowienia FOREIGN KEY (ZamowienieID) REFERENCES Zamowienia(ZamowienieID),
    CONSTRAINT FK_Platnosci_Metody FOREIGN KEY (MetodaID) REFERENCES MetodyPlatnosci(MetodaID),
    CONSTRAINT CK_Platnosci_Kwota CHECK (Kwota > 0),
    CONSTRAINT CK_Platnosci_Status CHECK (Status IN ('OCZEKUJACA', 'ZAKSIEGOWANA', 'ODRZUCONA', 'ZWROCONA')),
    CONSTRAINT CK_Platnosci_Data CHECK (
        (Status IN ('ZAKSIEGOWANA', 'ZWROCONA') AND DataZaksiegowania IS NOT NULL) OR
        (Status IN ('OCZEKUJACA', 'ODRZUCONA') AND DataZaksiegowania IS NULL))
);

-- KalendarzProdukcji
-- Moce przerobowe zakładu w jednostce czasu (dzień).
CREATE TABLE KalendarzProdukcji (
    Data        date          NOT NULL,
    DostepneRbh decimal(6,2)  NOT NULL DEFAULT 0,
    Uwagi       nvarchar(100) NULL,
    CONSTRAINT PK_KalendarzProdukcji PRIMARY KEY (Data),
    CONSTRAINT CK_KalendarzProdukcji_Rbh CHECK (DostepneRbh >= 0)
);

-- ZleceniaProdukcyjne
-- Zlecenie wytworzenia określonej liczby sztuk jednego produktu – dla konkretnej pozycji zamówienia albo na magazyn.
CREATE TABLE ZleceniaProdukcyjne (
    ZlecenieID       int IDENTITY(1,1) NOT NULL,
    ProduktID        int           NOT NULL,
    ZamowienieID     int           NULL,
    Ilosc            int           NOT NULL,
    KosztJednostkowy decimal(10,2) NOT NULL,
    RbhNaSztuke      decimal(8,3)  NOT NULL,
    WymaganeRbh      AS (CAST(Ilosc * RbhNaSztuke AS decimal(12,3))) PERSISTED,
    DataUtworzenia   datetime2(0)  NOT NULL DEFAULT SYSDATETIME(),
    PlanowanyStart   date          NULL,
    PlanowanyKoniec  date          NULL,
    DataZakonczenia  date          NULL,
    Status           varchar(20)   NOT NULL DEFAULT 'ZAPLANOWANE',
    CONSTRAINT PK_ZleceniaProdukcyjne PRIMARY KEY (ZlecenieID),
    CONSTRAINT FK_Zlecenia_Produkty FOREIGN KEY (ProduktID) REFERENCES Produkty(ProduktID),
    CONSTRAINT FK_Zlecenia_PozycjeZamowienia FOREIGN KEY (ZamowienieID, ProduktID)
        REFERENCES PozycjeZamowienia(ZamowienieID, ProduktID),
    CONSTRAINT CK_Zlecenia_Ilosc CHECK (Ilosc > 0),
    CONSTRAINT CK_Zlecenia_Koszt CHECK (KosztJednostkowy >= 0 AND RbhNaSztuke > 0),
    CONSTRAINT CK_Zlecenia_Status CHECK (Status IN ('ZAPLANOWANE', 'W_TOKU', 'ZAKONCZONE', 'ANULOWANE')),
    CONSTRAINT CK_Zlecenia_Plan CHECK (PlanowanyKoniec IS NULL OR PlanowanyKoniec >= PlanowanyStart),
    CONSTRAINT CK_Zlecenia_Zakonczenie CHECK (
        (Status = 'ZAKONCZONE' AND DataZakonczenia IS NOT NULL) OR
        (Status <> 'ZAKONCZONE' AND DataZakonczenia IS NULL))
);

-- PlanProdukcji
-- Przydział roboczogodzin zlecenia do konkretnych dni.
CREATE TABLE PlanProdukcji (
    ZlecenieID      int          NOT NULL,
    Data            date         NOT NULL,
    PrzydzieloneRbh decimal(6,2) NOT NULL,
    CONSTRAINT PK_PlanProdukcji PRIMARY KEY (ZlecenieID, Data),
    CONSTRAINT FK_PlanProdukcji_Zlecenia FOREIGN KEY (ZlecenieID)
        REFERENCES ZleceniaProdukcyjne(ZlecenieID) ON DELETE CASCADE,
    CONSTRAINT FK_PlanProdukcji_Kalendarz FOREIGN KEY (Data) REFERENCES KalendarzProdukcji(Data),
    CONSTRAINT CK_PlanProdukcji_Rbh CHECK (PrzydzieloneRbh > 0)
);