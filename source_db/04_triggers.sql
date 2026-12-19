-- TR_PlanProdukcji_LimitMocy
-- Suma godzin przydzielonych w dniu nie moze przekroczyc DostepneRbh.
CREATE OR ALTER TRIGGER dbo.TR_PlanProdukcji_LimitMocy
ON dbo.PlanProdukcji
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1
        FROM dbo.KalendarzProdukcji k
        JOIN dbo.PlanProdukcji pp ON pp.Data = k.Data
        WHERE k.Data IN (SELECT Data FROM inserted)
        GROUP BY k.Data, k.DostepneRbh
        HAVING SUM(pp.PrzydzieloneRbh) > k.DostepneRbh)
        THROW 51001, N'Przekroczona moc przerobowa dnia.', 1;
END;
GO

-- TR_KalendarzProdukcji_LimitMocy
-- Druga strona tej samej reguly: nie mozna obnizyc mocy dnia ponizej godzin juz zaplanowanych.
CREATE OR ALTER TRIGGER dbo.TR_KalendarzProdukcji_LimitMocy
ON dbo.KalendarzProdukcji
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN dbo.PlanProdukcji pp ON pp.Data = i.Data
        GROUP BY i.Data, i.DostepneRbh
        HAVING SUM(pp.PrzydzieloneRbh) > i.DostepneRbh)
        THROW 51002, N'W tym dniu zaplanowano juz wiecej godzin. Najpierw przenies zlecenia.', 1;
END;
GO

-- TR_PozycjeZamowienia_TylkoAktywne
-- Zamowic mozna tylko aktywny produkt z aktywnej kategorii. Stare zamowienia na wycofane produkty pozostaja wazne.
CREATE OR ALTER TRIGGER dbo.TR_PozycjeZamowienia_TylkoAktywne
ON dbo.PozycjeZamowienia
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(ProduktID) RETURN;    -- zmiana ilosci w starym zamowieniu jest dozwolona
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN dbo.Produkty p  ON p.ProduktID = i.ProduktID
        JOIN dbo.Kategorie k ON k.KategoriaID = p.KategoriaID
        WHERE p.Aktywny = 0 OR k.Aktywny = 0)
        THROW 51003, N'Produkt lub jego kategoria sa wycofane ze sprzedazy.', 1;
END;
GO

-- TR_Zamowienia_LimitRabatu
-- Rabat nie moze przekroczyc Ustawienia.MaxRabat. Sprawdzany tylko przy zmianie rabatu, wiec obnizenie limitu nie blokuje starych zamowien.
CREATE OR ALTER TRIGGER dbo.TR_Zamowienia_LimitRabatu
ON dbo.Zamowienia
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(Rabat) RETURN;
    IF EXISTS (
        SELECT 1 FROM inserted i CROSS JOIN dbo.Ustawienia u
        WHERE i.Rabat > u.MaxRabat)
        THROW 51004, N'Rabat przekracza limit z tabeli Ustawienia.', 1;
END;
GO

-- TR_Zamowienia_KolejnoscStatusow
-- Status zmienia sie tylko zgodnie z p. 1.5. Nieoplacone zamowienie moze isc do realizacji wylacznie przy platnosci odroczonej.
CREATE OR ALTER TRIGGER dbo.TR_Zamowienia_KolejnoscStatusow
ON dbo.Zamowienia
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(Status) RETURN;
    IF EXISTS (
        SELECT 1
        FROM inserted i
        LEFT JOIN deleted d ON d.ZamowienieID = i.ZamowienieID
        WHERE (d.ZamowienieID IS NULL AND i.Status <> 'NOWE')
           OR (d.Status <> i.Status AND NOT EXISTS (
                SELECT 1 FROM (VALUES
                    ('NOWE',              'OPLACONE'),
                    ('NOWE',              'W_PRODUKCJI'),
                    ('NOWE',              'GOTOWE_DO_WYSYLKI'),
                    ('NOWE',              'ANULOWANE'),
                    ('OPLACONE',          'W_PRODUKCJI'),
                    ('OPLACONE',          'GOTOWE_DO_WYSYLKI'),
                    ('OPLACONE',          'ANULOWANE'),
                    ('W_PRODUKCJI',       'GOTOWE_DO_WYSYLKI'),
                    ('W_PRODUKCJI',       'ANULOWANE'),
                    ('GOTOWE_DO_WYSYLKI', 'WYSLANE'),
                    ('GOTOWE_DO_WYSYLKI', 'ANULOWANE')
                ) AS dozwolone(Z, Na)
                WHERE dozwolone.Z = d.Status AND dozwolone.Na = i.Status)))
        THROW 51005, N'Niedozwolona zmiana statusu zamowienia.', 1;
    -- z pominieciem OPLACONE tylko przy platnosci odroczonej
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN deleted d ON d.ZamowienieID = i.ZamowienieID
        WHERE d.Status = 'NOWE' AND i.Status IN ('W_PRODUKCJI', 'GOTOWE_DO_WYSYLKI')
          AND NOT EXISTS (
                SELECT 1 FROM dbo.Platnosci p
                JOIN dbo.MetodyPlatnosci m ON m.MetodaID = p.MetodaID
                WHERE p.ZamowienieID = i.ZamowienieID AND m.CzyOdroczona = 1
                  AND p.Status IN ('OCZEKUJACA', 'ZAKSIEGOWANA')))
        THROW 51006, N'Nieoplacone zamowienie moze isc do realizacji tylko przy platnosci odroczonej.', 1;
END;
GO

-- TR_ZleceniaProdukcyjne_KolejnoscStatusow
-- Ta sama zasada dla zlecen produkcyjnych.
CREATE OR ALTER TRIGGER dbo.TR_ZleceniaProdukcyjne_KolejnoscStatusow
ON dbo.ZleceniaProdukcyjne
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT UPDATE(Status) RETURN;
    IF EXISTS (
        SELECT 1
        FROM inserted i
        LEFT JOIN deleted d ON d.ZlecenieID = i.ZlecenieID
        WHERE (d.ZlecenieID IS NULL AND i.Status <> 'ZAPLANOWANE')
           OR (d.Status <> i.Status AND NOT EXISTS (
                SELECT 1 FROM (VALUES
                    ('ZAPLANOWANE', 'W_TOKU'),
                    ('ZAPLANOWANE', 'ANULOWANE'),
                    ('W_TOKU',      'ZAKONCZONE'),
                    ('W_TOKU',      'ANULOWANE')
                ) AS dozwolone(Z, Na)
                WHERE dozwolone.Z = d.Status AND dozwolone.Na = i.Status)))
        THROW 51007, N'Niedozwolona zmiana statusu zlecenia produkcyjnego.', 1;
END;
GO

-- TR_Produkty_UtworzStan
-- Nowy produkt od razu dostaje wiersz w MagazynProduktow ze stanem 0.
CREATE OR ALTER TRIGGER dbo.TR_Produkty_UtworzStan
ON dbo.Produkty
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO dbo.MagazynProduktow (ProduktID)
    SELECT i.ProduktID
    FROM inserted i
    WHERE NOT EXISTS (SELECT 1 FROM dbo.MagazynProduktow m WHERE m.ProduktID = i.ProduktID);
END;
GO