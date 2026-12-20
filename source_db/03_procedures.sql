-- ufn_RozlozRbh (funkcja pomocnicza)
-- Rozklada potrzebne godziny na wolne dni kalendarza: do przodu albo wstecz od terminu. Dla produkcji na magazyn uwzglednia limit mocy. Jesli suma wyniku jest mniejsza niz potrzeba, praca sie nie miesci.
CREATE OR ALTER FUNCTION dbo.ufn_RozlozRbh
(
    @Rbh            decimal(12,2),
    @Od             date,
    @Do             date,
    @Wstecz         bit,
    @MaxProcentMocy decimal(4,3)
)
RETURNS TABLE
AS RETURN
WITH Zajete AS (
    SELECT pp.Data,
           SUM(pp.PrzydzieloneRbh) AS Razem,
           SUM(CASE WHEN z.ZamowienieID IS NULL THEN pp.PrzydzieloneRbh ELSE 0 END) AS NaMagazyn
    FROM dbo.PlanProdukcji pp
    JOIN dbo.ZleceniaProdukcyjne z ON z.ZlecenieID = pp.ZlecenieID
    WHERE pp.Data >= @Od AND (@Do IS NULL OR pp.Data <= @Do)
    GROUP BY pp.Data
),
Moc AS (
    SELECT k.Data,
           k.DostepneRbh - ISNULL(zj.Razem, 0) AS WolneOgolem,
           ROUND(k.DostepneRbh * @MaxProcentMocy, 2, 1) - ISNULL(zj.NaMagazyn, 0) AS WolneNaMagazyn
    FROM dbo.KalendarzProdukcji k
    LEFT JOIN Zajete zj ON zj.Data = k.Data
    WHERE k.Data >= @Od AND (@Do IS NULL OR k.Data <= @Do)
),
Wolne AS (
    SELECT Data,
           CAST(CASE WHEN @MaxProcentMocy IS NOT NULL AND WolneNaMagazyn < WolneOgolem
                     THEN WolneNaMagazyn ELSE WolneOgolem END AS decimal(8,2)) AS Wolne
    FROM Moc
),
Narastajaco AS (
    SELECT Data, Wolne,
           SUM(Wolne) OVER (
               ORDER BY CASE WHEN @Wstecz = 1 THEN -DATEDIFF(day, '20000101', Data)
                             ELSE DATEDIFF(day, '20000101', Data) END
               ROWS UNBOUNDED PRECEDING) AS Suma
    FROM Wolne
    WHERE Wolne > 0
)
SELECT Data,
       CAST(CASE WHEN Suma <= @Rbh THEN Wolne ELSE @Rbh - (Suma - Wolne) END AS decimal(6,2)) AS PrzydzieloneRbh
FROM Narastajaco
WHERE Suma - Wolne < @Rbh;
GO

-- usp_ZablokujPlanowanie
-- Blokada na czas transakcji. Dzieki niej dwie osoby nie zaplanuja naraz tych samych godzin ani sztuk.
CREATE OR ALTER PROCEDURE dbo.usp_ZablokujPlanowanie
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Wynik int;
    EXEC @Wynik = sp_getapplock @Resource = N'PlanowanieProdukcji', @LockMode = 'Exclusive',
                                @LockOwner = 'Transaction', @LockTimeout = 15000;
    IF @Wynik < 0
        THROW 50001, N'System jest zajety planowaniem innego zamowienia. Sprobuj ponownie.', 1;
END;
GO

-- usp_UtworzZlecenie
-- Tworzy zlecenie razem z przydzialem godzin i zapamietuje koszt oraz czas 1 sztuki. Gdy praca sie nie miesci, nic nie zapisuje. Wolana przez inne procedury.
CREATE OR ALTER PROCEDURE dbo.usp_UtworzZlecenie
    @ProduktID      int,
    @ZamowienieID   int,                    
    @Ilosc          int,
    @Od             date,
    @Do             date,                   
    @Wstecz         bit          = 0,
    @MaxProcentMocy decimal(4,3) = NULL,
    @ZlecenieID     int          = NULL OUTPUT,
    @Koniec         date         = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SELECT @ZlecenieID = NULL, @Koniec = NULL;
    DECLARE @RbhNaSztuke decimal(8,3), @Koszt decimal(10,2), @Rbh decimal(12,2), @Start date;
    DECLARE @Plan TABLE (Data date PRIMARY KEY, Rbh decimal(6,2) NOT NULL);
    SELECT @RbhNaSztuke = RbhNaSztuke, @Koszt = KosztWytworzenia
    FROM dbo.vw_KosztProduktu
    WHERE ProduktID = @ProduktID;
    IF @RbhNaSztuke IS NULL
        THROW 50002, N'Nie ma takiego produktu albo tabela Ustawienia jest pusta.', 1;
    IF @RbhNaSztuke <= 0
        THROW 50003, N'Produkt nie ma receptury ani czasu montazu, wiec nie da sie zaplanowac produkcji.', 1;
    SET @Rbh = CEILING(@Ilosc * @RbhNaSztuke * 100) / 100.0;
    INSERT INTO @Plan (Data, Rbh)
    SELECT Data, PrzydzieloneRbh
    FROM dbo.ufn_RozlozRbh(@Rbh, @Od, @Do, @Wstecz, @MaxProcentMocy);
    IF (SELECT ISNULL(SUM(Rbh), 0) FROM @Plan) < @Rbh
        RETURN;
    SELECT @Start = MIN(Data), @Koniec = MAX(Data) FROM @Plan;
    INSERT INTO dbo.ZleceniaProdukcyjne
        (ProduktID, ZamowienieID, Ilosc, KosztJednostkowy, RbhNaSztuke, PlanowanyStart, PlanowanyKoniec)
    VALUES (@ProduktID, @ZamowienieID, @Ilosc, @Koszt, @RbhNaSztuke, @Start, @Koniec);
    SET @ZlecenieID = SCOPE_IDENTITY();
    INSERT INTO dbo.PlanProdukcji (ZlecenieID, Data, PrzydzieloneRbh)
    SELECT @ZlecenieID, Data, Rbh FROM @Plan;
END;
GO

-- usp_UzupelnijKalendarz
-- Dodaje brakujace dni do kalendarza: robocze z podana liczba godzin, weekendy z zerem. Istniejacych dni nie zmienia.
CREATE OR ALTER PROCEDURE dbo.usp_UzupelnijKalendarz
    @Od          date,
    @Do          date,
    @RbhDziennie decimal(6,2)
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Data date = @Od;
    WHILE @Data <= @Do
    BEGIN
        IF NOT EXISTS (SELECT 1 FROM dbo.KalendarzProdukcji WHERE Data = @Data)
            INSERT INTO dbo.KalendarzProdukcji (Data, DostepneRbh, Uwagi)
            VALUES (@Data,
                    CASE WHEN DATEDIFF(day, '19000101', @Data) % 7 >= 5 THEN 0 ELSE @RbhDziennie END,
                    CASE WHEN DATEDIFF(day, '19000101', @Data) % 7 >= 5 THEN N'weekend' END);
        SET @Data = DATEADD(day, 1, @Data);
    END;
END;
GO

-- usp_PrzydzielPozycje
-- Realizuje decyzje z p. 1.3 dla jednej pozycji: probuje sposobow od najmniej do najbardziej obciazajacego magazyn i zapisuje pierwszy, ktory zdazy na termin.
CREATE OR ALTER PROCEDURE dbo.usp_PrzydzielPozycje
    @ZamowienieID  int,
    @ProduktID     int,
    @Termin        date,                 
    @Tryb          tinyint,
    @Ok            bit         OUTPUT,
    @Decyzja       varchar(20) OUTPUT,
    @Koniec        date        OUTPUT,
    @DataSymulacji date        = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Dzis date = ISNULL(@DataSymulacji, CAST(GETDATE() AS date));
    DECLARE @Od date = DATEADD(day, 1, @Dzis),
            @Do date = DATEADD(day, -1, @Termin);   
    DECLARE @Ilosc int, @Dostepne int = 0, @Minimum int = 0, @DniDaleki int,
            @ZMagazynu int, @DoProdukcji int, @ZlecenieID int, @Krok tinyint;
    SELECT @Ok = 0, @Decyzja = NULL, @Koniec = NULL;
    SELECT @Ilosc = Ilosc FROM dbo.PozycjeZamowienia
    WHERE ZamowienieID = @ZamowienieID AND ProduktID = @ProduktID;
    SELECT @Dostepne = Dostepne, @Minimum = StanMinimalny
    FROM dbo.MagazynProduktow WHERE ProduktID = @ProduktID;
    SELECT @DniDaleki = DniDalekiTermin FROM dbo.Ustawienia;
    SET @Krok = CASE WHEN @Tryb = 2 THEN 3
                     WHEN DATEDIFF(day, @Dzis, @Termin) >= @DniDaleki THEN 1
                     ELSE 2 END;
    WHILE @Krok <= 3 AND @Ok = 0
    BEGIN
        SET @ZMagazynu = CASE @Krok
                             WHEN 1 THEN 0
                             WHEN 2 THEN CASE WHEN @Dostepne > @Minimum THEN @Dostepne - @Minimum ELSE 0 END
                             ELSE @Dostepne END;
        IF @ZMagazynu > @Ilosc SET @ZMagazynu = @Ilosc;
        SET @DoProdukcji = @Ilosc - @ZMagazynu;
        IF @DoProdukcji = 0
            SELECT @Ok = 1, @Koniec = @Dzis;
        ELSE
        BEGIN
            DECLARE @Wstecz bit = CASE WHEN @Krok = 1 THEN 1 ELSE 0 END;
            EXEC dbo.usp_UtworzZlecenie
                 @ProduktID = @ProduktID, @ZamowienieID = @ZamowienieID, @Ilosc = @DoProdukcji,
                 @Od = @Od, @Do = @Do, @Wstecz = @Wstecz,
                 @ZlecenieID = @ZlecenieID OUTPUT, @Koniec = @Koniec OUTPUT;
            IF @ZlecenieID IS NOT NULL SET @Ok = 1;
        END;
        IF @Ok = 0 SET @Krok += 1;
    END;
    IF @Ok = 0 RETURN;
    SET @Decyzja = CASE @Krok WHEN 1 THEN 'PRODUKCJA'
                              WHEN 2 THEN 'NADWYZKA MAGAZYNU'
                              ELSE 'CALY MAGAZYN' END;
    UPDATE dbo.PozycjeZamowienia
    SET IloscZMagazynu = @ZMagazynu, IloscDoProdukcji = @DoProdukcji
    WHERE ZamowienieID = @ZamowienieID AND ProduktID = @ProduktID;
    IF @ZMagazynu > 0
        UPDATE dbo.MagazynProduktow
        SET Zarezerwowane = Zarezerwowane + @ZMagazynu
        WHERE ProduktID = @ProduktID;
END;
GO

-- TypPozycje (typ tabelaryczny)
-- Typ tabelaryczny, ktorym przekazujemy do procedury liste produktow i ilosci.
IF TYPE_ID(N'dbo.TypPozycje') IS NULL
    CREATE TYPE dbo.TypPozycje AS TABLE
    (
        ProduktID int NOT NULL PRIMARY KEY,
        Ilosc     int NOT NULL CHECK (Ilosc > 0)
    );
GO

-- usp_ZlozZamowienie
-- Sklada cale zamowienie albo je odrzuca i podaje najwczesniejszy mozliwy termin. Z @TylkoSprawdz = 1 pokazuje decyzje bez zapisywania. Zwraca 0, gdy zamowienie jest wykonalne, i 1, gdy termin jest nierealny.
CREATE OR ALTER PROCEDURE dbo.usp_ZlozZamowienie
    @KlientID        int,
    @Pozycje         dbo.TypPozycje READONLY,
    @AdresID         int          = NULL,   
    @WymaganyTermin  date         = NULL,
    @KosztWysylki    decimal(8,2) = 0,
    @TylkoSprawdz    bit          = 0,
    @ZamowienieID    int          = NULL OUTPUT,
    @PlanowanyTermin date         = NULL OUTPUT,
    @DataSymulacji   date         = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @Dzis date = ISNULL(@DataSymulacji, CAST(GETDATE() AS date)),
            @Wlasna bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END,
            @Tryb tinyint = 1, @Ok bit, @OkPozycji bit, @Odrzucone bit = 0,
            @ProduktID int, @Decyzja varchar(20), @Koniec date, @KoniecPozycji date,
            @TerminProby date, @TrybPozycji tinyint;
    DECLARE @Wynik TABLE (ProduktID int, Ilosc int, ZMagazynu int, DoProdukcji int,
                          Decyzja varchar(20), KoniecProdukcji date);
    SELECT @ZamowienieID = NULL, @PlanowanyTermin = NULL;
    IF NOT EXISTS (SELECT 1 FROM @Pozycje)
        THROW 50010, N'Zamowienie musi miec co najmniej jedna pozycje.', 1;
    IF EXISTS (SELECT 1 FROM @Pozycje x WHERE NOT EXISTS
                  (SELECT 1 FROM dbo.Produkty p WHERE p.ProduktID = x.ProduktID))
        THROW 50011, N'Na liscie jest produkt, ktorego nie ma w katalogu.', 1;
    IF @AdresID IS NULL
        SELECT @AdresID = AdresID FROM dbo.Adresy WHERE KlientID = @KlientID AND CzyGlowny = 1;
    IF @AdresID IS NULL
        THROW 50012, N'Klient nie ma adresu glownego. Podaj adres dostawy.', 1;
    BEGIN TRY
        IF @Wlasna = 1 BEGIN TRANSACTION;
        EXEC dbo.usp_ZablokujPlanowanie;
        SAVE TRANSACTION PrzedZamowieniem;
        INSERT INTO dbo.Zamowienia (KlientID, AdresDostawyID, DataZlozenia, WymaganyTermin, KosztWysylki)
        VALUES (@KlientID, @AdresID, @Dzis, @WymaganyTermin, @KosztWysylki);
        SET @ZamowienieID = SCOPE_IDENTITY();
        INSERT INTO dbo.PozycjeZamowienia
            (ZamowienieID, ProduktID, Ilosc, CenaJednostkowa, IloscZMagazynu, IloscDoProdukcji)
        SELECT @ZamowienieID, x.ProduktID, x.Ilosc, p.CenaKatalogowa, 0, x.Ilosc
        FROM @Pozycje x
        JOIN dbo.Produkty p ON p.ProduktID = x.ProduktID;
    
        WHILE @Tryb <= 3
        BEGIN
            SAVE TRANSACTION PrzedPlanem;
            DELETE FROM @Wynik WHERE ProduktID IS NOT NULL;
            SELECT @Ok = 1, @Koniec = @Dzis, @ProduktID = NULL,
                   @TerminProby = CASE WHEN @Tryb = 3 THEN NULL ELSE @WymaganyTermin END,
                   @TrybPozycji = CASE WHEN @Tryb = 1 THEN 1 ELSE 2 END;
            SELECT @ProduktID = MIN(ProduktID) FROM @Pozycje;
            WHILE @ProduktID IS NOT NULL AND @Ok = 1
            BEGIN
                EXEC dbo.usp_PrzydzielPozycje
                     @ZamowienieID = @ZamowienieID, @ProduktID = @ProduktID,
                     @Termin = @TerminProby, @Tryb = @TrybPozycji,
                     @Ok = @OkPozycji OUTPUT, @Decyzja = @Decyzja OUTPUT, @Koniec = @KoniecPozycji OUTPUT,
                     @DataSymulacji = @Dzis;
                IF @OkPozycji = 0
                    SET @Ok = 0;
                ELSE
                BEGIN
                    IF @KoniecPozycji > @Koniec SET @Koniec = @KoniecPozycji;
                    INSERT INTO @Wynik
                    SELECT ProduktID, Ilosc, IloscZMagazynu, IloscDoProdukcji, @Decyzja,
                           CASE WHEN IloscDoProdukcji > 0 THEN @KoniecPozycji END
                    FROM dbo.PozycjeZamowienia
                    WHERE ZamowienieID = @ZamowienieID AND ProduktID = @ProduktID;
                END;
                SELECT @ProduktID = MIN(ProduktID) FROM @Pozycje WHERE ProduktID > @ProduktID;
            END;
            SET @PlanowanyTermin = DATEADD(day, 1, @Koniec);   -- 1 dzien na pakowanie i wysylke
            IF @Ok = 1 AND (@TerminProby IS NULL OR @PlanowanyTermin <= @TerminProby)
                BREAK;
            ROLLBACK TRANSACTION PrzedPlanem;
            SET @Tryb += 1;
        END;
        IF @Tryb > 3
            THROW 50013, N'W kalendarzu produkcji brakuje wolnych godzin. Uzupelnij kalendarz na kolejne dni.', 1;
        IF @Tryb = 3 AND @WymaganyTermin IS NOT NULL SET @Odrzucone = 1;
        IF @Odrzucone = 1 OR @TylkoSprawdz = 1
        BEGIN
            ROLLBACK TRANSACTION PrzedZamowieniem;
            SET @ZamowienieID = NULL;
        END
        ELSE
            UPDATE dbo.Zamowienia SET PlanowanyTermin = @PlanowanyTermin
            WHERE ZamowienieID = @ZamowienieID;
        IF @Wlasna = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @Wlasna = 1 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
    SELECT CASE WHEN @Odrzucone = 1 THEN 'ODRZUCONE: TERMIN NIEREALNY'
                WHEN @TylkoSprawdz = 1 THEN 'MOZLIWE (TYLKO SPRAWDZENIE)'
                ELSE 'PRZYJETE' END AS Wynik,
           @ZamowienieID    AS ZamowienieID,
           @WymaganyTermin  AS WymaganyTermin,
           @PlanowanyTermin AS PlanowanyTermin,
           w.ProduktID, p.Nazwa AS Produkt, w.Ilosc, w.ZMagazynu, w.DoProdukcji, w.Decyzja, w.KoniecProdukcji
    FROM @Wynik w
    JOIN dbo.Produkty p ON p.ProduktID = w.ProduktID;
    RETURN CASE WHEN @Odrzucone = 1 THEN 1 ELSE 0 END;
END;
GO

-- ufn_PlanUzupelnienia (funkcja pomocnicza)
-- Liczy popyt, cel i brakujaca ilosc dla kazdego produktu w sprzedazy (p. 1.4). Odejmuje sztuki juz zlecone, wiec drugie uruchomienie nie zdubluje produkcji.
CREATE OR ALTER FUNCTION dbo.ufn_PlanUzupelnienia
(
    @Miesiac       date,            
    @ProcentPopytu decimal(4,3)
)
RETURNS TABLE
AS RETURN
    SELECT s.ProduktID, s.Produkt, s.Kategoria,
           ISNULL(pm.Popyt, 0)       AS Popyt,
           s.Dostepne,
           s.StanMinimalny,
           s.WProdukcjiNaMagazyn,
           c.Cel,
           CASE WHEN c.Cel > s.Dostepne + s.WProdukcjiNaMagazyn
                THEN c.Cel - s.Dostepne - s.WProdukcjiNaMagazyn ELSE 0 END AS DoProdukcji
    FROM dbo.vw_StanMagazynu s
    LEFT JOIN dbo.vw_PopytMiesieczny pm
           ON pm.ProduktID = s.ProduktID
          AND pm.Miesiac = DATEFROMPARTS(YEAR(@Miesiac), MONTH(@Miesiac), 1)
    CROSS APPLY (
        SELECT CASE WHEN CEILING(ISNULL(pm.Popyt, 0) * @ProcentPopytu) > s.StanMinimalny
                    THEN CAST(CEILING(ISNULL(pm.Popyt, 0) * @ProcentPopytu) AS int)
                    ELSE s.StanMinimalny END AS Cel
    ) c
    WHERE s.WSprzedazy = 1;
GO

-- usp_UzupelnijMagazyn
-- Tworzy zlecenia na magazyn w granicach limitu popytu i limitu mocy. Domyslnie tylko podglad.
CREATE OR ALTER PROCEDURE dbo.usp_UzupelnijMagazyn
    @Miesiac        date         = NULL,    -- NULL = poprzedni miesiac
    @ProcentPopytu  decimal(4,3) = 0.500,
    @MaxProcentMocy decimal(4,3) = 0.300,
    @Dni            int          = 30,      -- w ilu najblizszych dniach to zmiescic
    @TylkoPodglad   bit          = 1,
    @DataSymulacji  date         = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @Dzis date = ISNULL(@DataSymulacji, CAST(GETDATE() AS date)),
            @Wlasna bit = CASE WHEN @@TRANCOUNT = 0 THEN 1 ELSE 0 END;
    DECLARE @Od date = DATEADD(day, 1, @Dzis), @Do date = DATEADD(day, @Dni, @Dzis);
    DECLARE @Lp int = 1, @Ile int, @ProduktID int, @Ilosc int, @Miesci int,
            @RbhNaSztuke decimal(8,3), @ZlecenieID int;
    DECLARE @Plan TABLE (Lp int PRIMARY KEY, ProduktID int, Popyt int, Dostepne int, StanMinimalny int,
                         WProdukcji int, Cel int, Potrzeba int, Zaplanowano int, ZlecenieID int);
    IF @Miesiac IS NULL SET @Miesiac = DATEADD(month, -1, @Dzis);
    IF @ProcentPopytu < 0 OR @ProcentPopytu > 1 OR @MaxProcentMocy <= 0 OR @MaxProcentMocy > 1
        THROW 50020, N'Procent popytu musi byc z zakresu 0-1, a procent mocy wiekszy od 0 i najwyzej 1.', 1;
    BEGIN TRY
        IF @Wlasna = 1 BEGIN TRANSACTION;
        EXEC dbo.usp_ZablokujPlanowanie;
        SAVE TRANSACTION PrzedUzupelnieniem;
        INSERT INTO @Plan
        SELECT ROW_NUMBER() OVER (ORDER BY
                   CASE WHEN Dostepne + WProdukcjiNaMagazyn < StanMinimalny THEN 0 ELSE 1 END,
                   Popyt DESC, ProduktID),
               ProduktID, Popyt, Dostepne, StanMinimalny, WProdukcjiNaMagazyn, Cel, DoProdukcji, 0, NULL
        FROM dbo.ufn_PlanUzupelnienia(@Miesiac, @ProcentPopytu)
        WHERE DoProdukcji > 0;
        SET @Ile = @@ROWCOUNT;
        WHILE @Lp <= @Ile
        BEGIN
            SELECT @ProduktID = ProduktID, @Ilosc = Potrzeba FROM @Plan WHERE Lp = @Lp;
            SELECT @RbhNaSztuke = RbhNaSztuke FROM dbo.vw_KosztProduktu WHERE ProduktID = @ProduktID;
            SELECT @Miesci = CASE WHEN @RbhNaSztuke > 0
                                  THEN FLOOR(ISNULL(SUM(PrzydzieloneRbh), 0) / @RbhNaSztuke) ELSE 0 END
            FROM dbo.ufn_RozlozRbh(CEILING(@Ilosc * @RbhNaSztuke * 100) / 100.0, @Od, @Do, 0, @MaxProcentMocy);
            IF @Miesci < @Ilosc SET @Ilosc = @Miesci;
            SET @ZlecenieID = NULL;
            IF @Ilosc > 0
                EXEC dbo.usp_UtworzZlecenie
                     @ProduktID = @ProduktID, @ZamowienieID = NULL, @Ilosc = @Ilosc,
                     @Od = @Od, @Do = @Do, @MaxProcentMocy = @MaxProcentMocy,
                     @ZlecenieID = @ZlecenieID OUTPUT;
            UPDATE @Plan
            SET Zaplanowano = CASE WHEN @ZlecenieID IS NULL THEN 0 ELSE @Ilosc END,
                ZlecenieID  = CASE WHEN @TylkoPodglad = 1 THEN NULL ELSE @ZlecenieID END
            WHERE Lp = @Lp;
            SET @Lp += 1;
        END;
        IF @TylkoPodglad = 1 ROLLBACK TRANSACTION PrzedUzupelnieniem;
        IF @Wlasna = 1 COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @Wlasna = 1 AND @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
    SELECT pl.Lp, pl.ProduktID, p.Nazwa AS Produkt, pl.Popyt, pl.Dostepne, pl.StanMinimalny,
           pl.WProdukcji, pl.Cel, pl.Potrzeba, pl.Zaplanowano,
           pl.Potrzeba - pl.Zaplanowano AS NieZmiesciloSie, pl.ZlecenieID
    FROM @Plan pl
    JOIN dbo.Produkty p ON p.ProduktID = pl.ProduktID
    ORDER BY pl.Lp;
END;
GO

-- usp_DodajKlienta
-- Zaklada konto klienta indywidualnego (I) albo firmy (F).
CREATE OR ALTER PROCEDURE dbo.usp_DodajKlienta
    @TypKlienta    char(1),
    @Email         nvarchar(150),
    @Imie          nvarchar(50)  = NULL,
    @Nazwisko      nvarchar(80)  = NULL,
    @NazwaFirmy    nvarchar(150) = NULL,
    @NIP           char(10)      = NULL,
    @Telefon       varchar(20)   = NULL,
    @KlientID      int           = NULL OUTPUT,
    @DataSymulacji date          = NULL
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Dzis date = ISNULL(@DataSymulacji, CAST(GETDATE() AS date));
    IF EXISTS (SELECT 1 FROM dbo.Klienci WHERE Email = @Email)
        THROW 50030, N'Konto z tym adresem e-mail juz istnieje.', 1;
    INSERT INTO dbo.Klienci (TypKlienta, Imie, Nazwisko, NazwaFirmy, NIP, Email, Telefon, DataRejestracji)
    VALUES (@TypKlienta, @Imie, @Nazwisko, @NazwaFirmy, @NIP, @Email, @Telefon, @Dzis);
    SET @KlientID = SCOPE_IDENTITY();
END;
GO

-- usp_DodajAdres
-- Dodaje adres. Pierwszy adres klienta zawsze staje sie glowny, a nowy glowny zastepuje poprzedni.
CREATE OR ALTER PROCEDURE dbo.usp_DodajAdres
    @KlientID    int,
    @Ulica       nvarchar(100),
    @KodPocztowy varchar(10),
    @Miasto      nvarchar(60),
    @KodISO      char(2) = 'PL',
    @CzyGlowny   bit     = 0,
    @AdresID     int     = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRANSACTION;
    IF NOT EXISTS (SELECT 1 FROM dbo.Adresy WITH (UPDLOCK, HOLDLOCK)
                   WHERE KlientID = @KlientID AND CzyGlowny = 1)
        SET @CzyGlowny = 1;
    ELSE IF @CzyGlowny = 1
        UPDATE dbo.Adresy SET CzyGlowny = 0 WHERE KlientID = @KlientID AND CzyGlowny = 1;
    INSERT INTO dbo.Adresy (KlientID, Ulica, KodPocztowy, Miasto, KodISO, CzyGlowny)
    VALUES (@KlientID, @Ulica, @KodPocztowy, @Miasto, @KodISO, @CzyGlowny);
    SET @AdresID = SCOPE_IDENTITY();
    COMMIT TRANSACTION;
END;
GO

-- usp_PrzyznajRabat
-- Przyznaje rabat zamowieniu o statusie NOWE. Limitu pilnuje trigger.
CREATE OR ALTER PROCEDURE dbo.usp_PrzyznajRabat
    @ZamowienieID int,
    @Rabat        decimal(4,3)
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE dbo.Zamowienia SET Rabat = @Rabat
    WHERE ZamowienieID = @ZamowienieID AND Status = 'NOWE';
    IF @@ROWCOUNT = 0
        THROW 50040, N'Rabat mozna przyznac tylko zamowieniu o statusie NOWE.', 1;
END;
GO

-- usp_OdswiezStatusZamowienia
-- Ustawia status zamowienia na podstawie jego zlecen. Wolana po platnosci oraz po rozpoczeciu i zakonczeniu produkcji.
CREATE OR ALTER PROCEDURE dbo.usp_OdswiezStatusZamowienia
    @ZamowienieID int
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Status varchar(20), @Nowy varchar(20);
    SELECT @Status = Status FROM dbo.Zamowienia WHERE ZamowienieID = @ZamowienieID;
    IF @Status NOT IN ('NOWE', 'OPLACONE', 'W_PRODUKCJI') RETURN;
    IF @Status = 'NOWE' AND NOT EXISTS (
            SELECT 1 FROM dbo.Platnosci p
            JOIN dbo.MetodyPlatnosci m ON m.MetodaID = p.MetodaID
            WHERE p.ZamowienieID = @ZamowienieID AND m.CzyOdroczona = 1
              AND p.Status IN ('OCZEKUJACA', 'ZAKSIEGOWANA'))
        RETURN;
    IF NOT EXISTS (SELECT 1 FROM dbo.ZleceniaProdukcyjne
                   WHERE ZamowienieID = @ZamowienieID AND Status IN ('ZAPLANOWANE', 'W_TOKU'))
        SET @Nowy = 'GOTOWE_DO_WYSYLKI';
    ELSE IF EXISTS (SELECT 1 FROM dbo.ZleceniaProdukcyjne
                    WHERE ZamowienieID = @ZamowienieID AND Status IN ('W_TOKU', 'ZAKONCZONE'))
        SET @Nowy = 'W_PRODUKCJI';
    IF @Nowy <> @Status
        UPDATE dbo.Zamowienia SET Status = @Nowy WHERE ZamowienieID = @ZamowienieID;
END;
GO

-- usp_RejestrujPlatnosc
-- Zapisuje rozpoczeta platnosc z zewnetrznego systemu. Platnosc odroczona pozwala od razu ruszyc z realizacja.
CREATE OR ALTER PROCEDURE dbo.usp_RejestrujPlatnosc
    @ZamowienieID  int,
    @MetodaID      int,
    @Kwota         decimal(12,2),
    @IdTransakcji  varchar(64),
    @DataSymulacji date = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @Teraz datetime2 = ISNULL(CAST(@DataSymulacji AS datetime2), SYSDATETIME());
    BEGIN TRANSACTION;
    IF NOT EXISTS (SELECT 1 FROM dbo.Zamowienia WITH (UPDLOCK)
                   WHERE ZamowienieID = @ZamowienieID AND Status <> 'ANULOWANE')
        THROW 50041, N'Nie ma takiego zamowienia albo zostalo anulowane.', 1;
    INSERT INTO dbo.Platnosci (ZamowienieID, MetodaID, Kwota, IdTransakcji, DataUtworzenia)
    VALUES (@ZamowienieID, @MetodaID, @Kwota, @IdTransakcji, @Teraz);
    EXEC dbo.usp_OdswiezStatusZamowienia @ZamowienieID;
    COMMIT TRANSACTION;
END;
GO

-- usp_RozliczPlatnosc
-- Zapisuje wynik platnosci. Po wplacie calej kwoty zamowienie dostaje status OPLACONE.
CREATE OR ALTER PROCEDURE dbo.usp_RozliczPlatnosc
    @IdTransakcji  varchar(64),
    @Wynik         varchar(20),
    @DataSymulacji date = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @ZamowienieID int,
            @Teraz datetime2 = ISNULL(CAST(@DataSymulacji AS datetime2), SYSDATETIME());
    IF @Wynik IS NULL OR @Wynik NOT IN ('ZAKSIEGOWANA', 'ODRZUCONA')
        THROW 50042, N'Wynik platnosci to ZAKSIEGOWANA albo ODRZUCONA.', 1;
    BEGIN TRANSACTION;
    UPDATE dbo.Platnosci
    SET Status = @Wynik,
        DataZaksiegowania = CASE WHEN @Wynik = 'ZAKSIEGOWANA' THEN @Teraz END,
        @ZamowienieID = ZamowienieID
    WHERE IdTransakcji = @IdTransakcji AND Status = 'OCZEKUJACA';
    IF @@ROWCOUNT = 0
        THROW 50043, N'Nie ma oczekujacej platnosci o tym identyfikatorze.', 1;
    IF @Wynik = 'ZAKSIEGOWANA'
    BEGIN
        UPDATE z SET Status = 'OPLACONE'
        FROM dbo.Zamowienia z
        JOIN dbo.vw_WartoscZamowienia w ON w.ZamowienieID = z.ZamowienieID
        WHERE z.ZamowienieID = @ZamowienieID AND z.Status = 'NOWE' AND w.Pozostalo <= 0;
        EXEC dbo.usp_OdswiezStatusZamowienia @ZamowienieID;
    END;
    COMMIT TRANSACTION;
END;
GO

-- usp_RozpocznijZlecenie
-- Rozpoczyna zlecenie. Zamowienie musi byc oplacone albo miec platnosc odroczona.
CREATE OR ALTER PROCEDURE dbo.usp_RozpocznijZlecenie
    @ZlecenieID int
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @ZamowienieID int;
    BEGIN TRANSACTION;
    EXEC dbo.usp_ZablokujPlanowanie;
    SELECT @ZamowienieID = ZamowienieID FROM dbo.ZleceniaProdukcyjne WHERE ZlecenieID = @ZlecenieID;
    IF EXISTS (SELECT 1 FROM dbo.Zamowienia WHERE ZamowienieID = @ZamowienieID AND Status = 'NOWE')
       AND NOT EXISTS (SELECT 1 FROM dbo.Platnosci p
                       JOIN dbo.MetodyPlatnosci m ON m.MetodaID = p.MetodaID
                       WHERE p.ZamowienieID = @ZamowienieID AND m.CzyOdroczona = 1
                         AND p.Status IN ('OCZEKUJACA', 'ZAKSIEGOWANA'))
        THROW 50044, N'Zamowienie nie jest oplacone i nie ma platnosci odroczonej.', 1;
    UPDATE dbo.ZleceniaProdukcyjne SET Status = 'W_TOKU'
    WHERE ZlecenieID = @ZlecenieID AND Status = 'ZAPLANOWANE';
    IF @@ROWCOUNT = 0
        THROW 50045, N'Rozpoczac mozna tylko zlecenie o statusie ZAPLANOWANE.', 1;
    IF @ZamowienieID IS NOT NULL
        EXEC dbo.usp_OdswiezStatusZamowienia @ZamowienieID;
    COMMIT TRANSACTION;
END;
GO

-- usp_ZakonczZlecenie
-- Przyjmuje sztuki na magazyn, rezerwuje je pod zamowienie i oddaje godziny z przyszlych dni, jesli zlecenie skonczono przed czasem.
CREATE OR ALTER PROCEDURE dbo.usp_ZakonczZlecenie
    @ZlecenieID    int,
    @DataSymulacji date = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @ProduktID int, @ZamowienieID int, @Ilosc int,
            @Dzis date = ISNULL(@DataSymulacji, CAST(GETDATE() AS date));
    BEGIN TRANSACTION;
    EXEC dbo.usp_ZablokujPlanowanie;
    UPDATE dbo.ZleceniaProdukcyjne
    SET Status = 'ZAKONCZONE', DataZakonczenia = @Dzis,
        @ProduktID = ProduktID, @ZamowienieID = ZamowienieID, @Ilosc = Ilosc
    WHERE ZlecenieID = @ZlecenieID AND Status = 'W_TOKU';
    IF @@ROWCOUNT = 0
        THROW 50046, N'Zakonczyc mozna tylko zlecenie o statusie W_TOKU.', 1;
    DELETE FROM dbo.PlanProdukcji WHERE ZlecenieID = @ZlecenieID AND Data > @Dzis;
    UPDATE dbo.MagazynProduktow
    SET StanFizyczny  = StanFizyczny + @Ilosc,
        Zarezerwowane = Zarezerwowane + CASE WHEN @ZamowienieID IS NULL THEN 0 ELSE @Ilosc END
    WHERE ProduktID = @ProduktID;
    IF @@ROWCOUNT = 0
        THROW 50047, N'Produkt nie ma wiersza w tabeli MagazynProduktow.', 1;
    IF @ZamowienieID IS NOT NULL
        EXEC dbo.usp_OdswiezStatusZamowienia @ZamowienieID;
    COMMIT TRANSACTION;
END;
GO

-- usp_WyslijZamowienie
-- Wydaje towar z magazynu i zamyka zamowienie.
CREATE OR ALTER PROCEDURE dbo.usp_WyslijZamowienie
    @ZamowienieID  int,
    @DataSymulacji date = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @Dzis date = ISNULL(@DataSymulacji, CAST(GETDATE() AS date));
    BEGIN TRANSACTION;
    EXEC dbo.usp_ZablokujPlanowanie;
    UPDATE dbo.Zamowienia SET Status = 'WYSLANE', DataWysylki = @Dzis
    WHERE ZamowienieID = @ZamowienieID AND Status = 'GOTOWE_DO_WYSYLKI';
    IF @@ROWCOUNT = 0
        THROW 50048, N'Wyslac mozna tylko zamowienie o statusie GOTOWE_DO_WYSYLKI.', 1;
    UPDATE m
    SET StanFizyczny  = m.StanFizyczny - pz.Ilosc,
        Zarezerwowane = m.Zarezerwowane - pz.Ilosc
    FROM dbo.MagazynProduktow m
    JOIN dbo.PozycjeZamowienia pz ON pz.ProduktID = m.ProduktID
    WHERE pz.ZamowienieID = @ZamowienieID;
    COMMIT TRANSACTION;
END;
GO

-- usp_AnulujZamowienie
-- Anuluje zamowienie przed wysylka: zwalnia rezerwacje i moc, zlecenia w toku przekazuje na magazyn, a zaksiegowane platnosci oznacza jako zwrocone.
CREATE OR ALTER PROCEDURE dbo.usp_AnulujZamowienie
    @ZamowienieID int
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRANSACTION;
    EXEC dbo.usp_ZablokujPlanowanie;
    UPDATE dbo.Zamowienia SET Status = 'ANULOWANE'
    WHERE ZamowienieID = @ZamowienieID AND Status NOT IN ('WYSLANE', 'ANULOWANE');
    IF @@ROWCOUNT = 0
        THROW 50049, N'Nie mozna anulowac zamowienia, ktore nie istnieje, zostalo wyslane lub juz anulowane.', 1;
    UPDATE m
    SET Zarezerwowane = m.Zarezerwowane - pz.IloscZMagazynu - w.Wyprodukowane
    FROM dbo.MagazynProduktow m
    JOIN dbo.PozycjeZamowienia pz ON pz.ProduktID = m.ProduktID
    CROSS APPLY (
        SELECT ISNULL(SUM(z.Ilosc), 0) AS Wyprodukowane
        FROM dbo.ZleceniaProdukcyjne z
        WHERE z.ZamowienieID = pz.ZamowienieID AND z.ProduktID = pz.ProduktID AND z.Status = 'ZAKONCZONE'
    ) w
    WHERE pz.ZamowienieID = @ZamowienieID;
    DELETE pp
    FROM dbo.PlanProdukcji pp
    JOIN dbo.ZleceniaProdukcyjne z ON z.ZlecenieID = pp.ZlecenieID
    WHERE z.ZamowienieID = @ZamowienieID AND z.Status = 'ZAPLANOWANE';
    UPDATE dbo.ZleceniaProdukcyjne SET Status = 'ANULOWANE'
    WHERE ZamowienieID = @ZamowienieID AND Status = 'ZAPLANOWANE';
    UPDATE dbo.ZleceniaProdukcyjne SET ZamowienieID = NULL
    WHERE ZamowienieID = @ZamowienieID AND Status = 'W_TOKU';
    UPDATE dbo.Platnosci
    SET Status = CASE Status WHEN 'ZAKSIEGOWANA' THEN 'ZWROCONA' ELSE 'ODRZUCONA' END
    WHERE ZamowienieID = @ZamowienieID AND Status IN ('ZAKSIEGOWANA', 'OCZEKUJACA');
    COMMIT TRANSACTION;
END;
GO