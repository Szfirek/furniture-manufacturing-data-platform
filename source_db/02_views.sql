-- ufn_Okresy (funkcja pomocnicza wymagana przez widoki okresowe)
-- Funkcja pomocnicza. Zwraca cztery wiersze: poczatek tygodnia, miesiaca, kwartalu i roku, do ktorych nalezy data. Dzieki niej raport okresowy to jeden widok zamiast czterech.
CREATE OR ALTER FUNCTION dbo.ufn_Okresy (@Data date)
RETURNS TABLE
AS RETURN
    SELECT o.Okres, o.PoczatekOkresu
    FROM (VALUES
        ('TYDZIEN', DATEADD(day, -(DATEDIFF(day, '19000101', @Data) % 7), @Data)), -- 1900-01-01 to poniedzialek
        ('MIESIAC', DATEFROMPARTS(YEAR(@Data), MONTH(@Data), 1)),
        ('KWARTAL', DATEFROMPARTS(YEAR(@Data), (DATEPART(quarter, @Data) - 1) * 3 + 1, 1)),
        ('ROK',     DATEFROMPARTS(YEAR(@Data), 1, 1))
    ) AS o(Okres, PoczatekOkresu);
GO

-- vw_KosztProduktu
-- Koszt materialow, czas i koszt wytworzenia 1 sztuki wedlug aktualnej receptury oraz marza wzgledem ceny katalogowej.
CREATE OR ALTER VIEW dbo.vw_KosztProduktu
AS
SELECT
    p.ProduktID,
    p.Nazwa                                   AS Produkt,
    k.Nazwa                                   AS Kategoria,
    p.CenaKatalogowa,
    r.KosztMaterialow,
    CAST(r.RbhCzesci + p.CzasMontazuRbh AS decimal(8,3)) AS RbhNaSztuke,
    CAST(r.KosztMaterialow + (r.RbhCzesci + p.CzasMontazuRbh) * u.StawkaRbh AS decimal(10,2)) AS KosztWytworzenia,
    CAST(p.CenaKatalogowa - r.KosztMaterialow
         - (r.RbhCzesci + p.CzasMontazuRbh) * u.StawkaRbh AS decimal(10,2)) AS Marza
FROM dbo.Produkty p
JOIN dbo.Kategorie k ON k.KategoriaID = p.KategoriaID
CROSS JOIN dbo.Ustawienia u
CROSS APPLY (
    SELECT ISNULL(SUM(s.Ilosc * c.KosztJednostkowy), 0) AS KosztMaterialow,
           ISNULL(SUM(s.Ilosc * t.RbhNaSztuke), 0)      AS RbhCzesci
    FROM dbo.SkladProduktu s
    JOIN dbo.Czesci c     ON c.CzescID = s.CzescID
    JOIN dbo.TypyCzesci t ON t.TypCzesciID = c.TypCzesciID
    WHERE s.ProduktID = p.ProduktID
) r;
GO

-- vw_KosztyProdukcji
-- Koszty zakonczonej produkcji kazdego produktu w tygodniach, miesiacach, kwartalach i latach. Liczone z kosztu zapamietanego w zleceniu, wiec zmiana cen czesci nie zmienia historii.
CREATE OR ALTER VIEW dbo.vw_KosztyProdukcji
AS
SELECT
    o.Okres,
    o.PoczatekOkresu,
    k.KategoriaID,
    k.Nazwa                               AS Kategoria,
    p.ProduktID,
    p.Nazwa                               AS Produkt,
    SUM(z.Ilosc)                          AS Wyprodukowano,
    SUM(z.WymaganeRbh)                    AS Rbh,
    SUM(z.Ilosc * z.KosztJednostkowy)     AS KosztCalkowity,
    CAST(SUM(z.Ilosc * z.KosztJednostkowy) / SUM(z.Ilosc) AS decimal(10,2)) AS SredniKosztSztuki
FROM dbo.ZleceniaProdukcyjne z
JOIN dbo.Produkty p  ON p.ProduktID = z.ProduktID
JOIN dbo.Kategorie k ON k.KategoriaID = p.KategoriaID
CROSS APPLY dbo.ufn_Okresy(z.DataZakonczenia) o
WHERE z.Status = 'ZAKONCZONE'
GROUP BY o.Okres, o.PoczatekOkresu, k.KategoriaID, k.Nazwa, p.ProduktID, p.Nazwa;
GO

-- vw_KosztyProdukcjiKategorii
-- Te same koszty zsumowane dla kategorii.
CREATE OR ALTER VIEW dbo.vw_KosztyProdukcjiKategorii
AS
SELECT
    Okres,
    PoczatekOkresu,
    KategoriaID,
    Kategoria,
    SUM(Wyprodukowano)  AS Wyprodukowano,
    SUM(Rbh)            AS Rbh,
    SUM(KosztCalkowity) AS KosztCalkowity,
    CAST(SUM(KosztCalkowity) / SUM(Wyprodukowano) AS decimal(10,2)) AS SredniKosztSztuki
FROM dbo.vw_KosztyProdukcji
GROUP BY Okres, PoczatekOkresu, KategoriaID, Kategoria;
GO

-- vw_WartoscZamowienia
-- Wartosc towaru, kwota rabatu, kwota do zaplaty z wysylka, suma zaksiegowanych wplat i kwota pozostala.
CREATE OR ALTER VIEW dbo.vw_WartoscZamowienia
AS
SELECT
    z.ZamowienieID,
    z.KlientID,
    w.WartoscTowaru,
    z.Rabat,
    w.WartoscTowaru - w.PoRabacie                    AS KwotaRabatu,
    z.KosztWysylki,
    w.PoRabacie + z.KosztWysylki                     AS DoZaplaty,
    pl.Zaplacono,
    w.PoRabacie + z.KosztWysylki - pl.Zaplacono      AS Pozostalo
FROM dbo.Zamowienia z
CROSS APPLY (
    SELECT CAST(ISNULL(SUM(pz.Ilosc * pz.CenaJednostkowa), 0) AS decimal(14,2)) AS WartoscTowaru,
           CAST(ROUND(ISNULL(SUM(pz.Ilosc * pz.CenaJednostkowa), 0) * (1 - z.Rabat), 2) AS decimal(14,2)) AS PoRabacie
    FROM dbo.PozycjeZamowienia pz
    WHERE pz.ZamowienieID = z.ZamowienieID
) w
CROSS APPLY (
    SELECT ISNULL(SUM(p.Kwota), 0) AS Zaplacono
    FROM dbo.Platnosci p
    WHERE p.ZamowienieID = z.ZamowienieID AND p.Status = 'ZAKSIEGOWANA'
) pl;
GO

-- vw_HistoriaZamowienKlienta
-- Wszystkie zamowienia klienta z rabatami. Przedzial czasu podaje sie w WHERE.
CREATE OR ALTER VIEW dbo.vw_HistoriaZamowienKlienta
AS
SELECT
    k.KlientID,
    CASE k.TypKlienta WHEN 'F' THEN k.NazwaFirmy ELSE k.Imie + N' ' + k.Nazwisko END AS Klient,
    z.ZamowienieID,
    z.DataZlozenia,
    z.Status,
    z.WymaganyTermin,
    z.PlanowanyTermin,
    z.DataWysylki,
    w.WartoscTowaru,
    z.Rabat,
    w.KwotaRabatu,
    w.DoZaplaty,
    w.Zaplacono
FROM dbo.Klienci k
JOIN dbo.Zamowienia z            ON z.KlientID = k.KlientID
JOIN dbo.vw_WartoscZamowienia w  ON w.ZamowienieID = z.ZamowienieID;
GO

-- vw_SprzedazKategorii
-- Liczba zamowien, sprzedane sztuki i przychod kategorii w okresach. Bez zamowien anulowanych, po rabacie, bez kosztu wysylki.
CREATE OR ALTER VIEW dbo.vw_SprzedazKategorii
AS
SELECT
    o.Okres,
    o.PoczatekOkresu,
    k.KategoriaID,
    k.Nazwa                           AS Kategoria,
    COUNT(DISTINCT z.ZamowienieID)    AS LiczbaZamowien,
    SUM(pz.Ilosc)                     AS SprzedanoSztuk,
    CAST(SUM(pz.Ilosc * pz.CenaJednostkowa * (1 - z.Rabat)) AS decimal(14,2)) AS Przychod
FROM dbo.Zamowienia z
JOIN dbo.PozycjeZamowienia pz ON pz.ZamowienieID = z.ZamowienieID
JOIN dbo.Produkty p           ON p.ProduktID = pz.ProduktID
JOIN dbo.Kategorie k          ON k.KategoriaID = p.KategoriaID
CROSS APPLY dbo.ufn_Okresy(CAST(z.DataZlozenia AS date)) o
WHERE z.Status <> 'ANULOWANE'
GROUP BY o.Okres, o.PoczatekOkresu, k.KategoriaID, k.Nazwa;
GO

-- vw_PopytMiesieczny
-- Ile sztuk produktu zamowiono w miesiacu. Pomija zamowienia anulowane i te z odleglym terminem. Na tym widoku opiera sie uzupelnianie magazynu (p. 1.4).
CREATE OR ALTER VIEW dbo.vw_PopytMiesieczny
AS
SELECT
    DATEFROMPARTS(YEAR(z.DataZlozenia), MONTH(z.DataZlozenia), 1) AS Miesiac,
    pz.ProduktID,
    SUM(pz.Ilosc)                                                 AS Popyt,
    COUNT(*)                                                      AS LiczbaZamowien
FROM dbo.Zamowienia z
JOIN dbo.PozycjeZamowienia pz ON pz.ZamowienieID = z.ZamowienieID
CROSS JOIN dbo.Ustawienia u
WHERE z.Status <> 'ANULOWANE'
  AND (z.WymaganyTermin IS NULL
       OR z.WymaganyTermin < DATEADD(day, u.DniDalekiTermin, CAST(z.DataZlozenia AS date)))
GROUP BY DATEFROMPARTS(YEAR(z.DataZlozenia), MONTH(z.DataZlozenia), 1), pz.ProduktID;
GO

-- vw_StanMagazynu
-- Biezacy stan, rezerwacje, sztuki w trakcie produkcji i ocena wzgledem stanu minimalnego.
CREATE OR ALTER VIEW dbo.vw_StanMagazynu
AS
SELECT
    p.ProduktID,
    p.Nazwa                   AS Produkt,
    k.Nazwa                   AS Kategoria,
    CAST(CASE WHEN p.Aktywny = 1 AND k.Aktywny = 1 THEN 1 ELSE 0 END AS bit) AS WSprzedazy,
    m.StanFizyczny,
    m.Zarezerwowane,
    m.Dostepne,
    m.StanMinimalny,
    w.NaMagazyn               AS WProdukcjiNaMagazyn,
    w.PodZamowienia           AS WProdukcjiPodZamowienia,
    CASE
        WHEN m.Dostepne >= m.StanMinimalny               THEN 'OK'
        WHEN m.Dostepne + w.NaMagazyn >= m.StanMinimalny THEN 'UZUPELNIANY'
        ELSE 'PONIZEJ MINIMUM'
    END                       AS Ocena
FROM dbo.MagazynProduktow m
JOIN dbo.Produkty p  ON p.ProduktID = m.ProduktID
JOIN dbo.Kategorie k ON k.KategoriaID = p.KategoriaID
CROSS APPLY (
    SELECT ISNULL(SUM(CASE WHEN z.ZamowienieID IS NULL     THEN z.Ilosc END), 0) AS NaMagazyn,
           ISNULL(SUM(CASE WHEN z.ZamowienieID IS NOT NULL THEN z.Ilosc END), 0) AS PodZamowienia
    FROM dbo.ZleceniaProdukcyjne z
    WHERE z.ProduktID = m.ProduktID AND z.Status IN ('ZAPLANOWANE', 'W_TOKU')
) w;
GO

-- vw_PlanProdukcji
-- Co i ile godzin produkujemy kazdego dnia, z informacja, czy pod zamowienie, czy na magazyn.
CREATE OR ALTER VIEW dbo.vw_PlanProdukcji
AS
SELECT
    pp.Data,
    z.ZlecenieID,
    p.Nazwa               AS Produkt,
    z.Ilosc,
    pp.PrzydzieloneRbh,
    z.WymaganeRbh,
    z.Status,
    CASE WHEN z.ZamowienieID IS NULL THEN 'NA MAGAZYN' ELSE 'POD ZAMOWIENIE' END AS Cel,
    z.ZamowienieID,
    zam.WymaganyTermin,
    z.PlanowanyStart,
    z.PlanowanyKoniec
FROM dbo.PlanProdukcji pp
JOIN dbo.ZleceniaProdukcyjne z ON z.ZlecenieID = pp.ZlecenieID
JOIN dbo.Produkty p            ON p.ProduktID = z.ProduktID
LEFT JOIN dbo.Zamowienia zam   ON zam.ZamowienieID = z.ZamowienieID;
GO

-- vw_ObciazenieMocy
-- Godziny zajete pod zamowienia i na magazyn, godziny wolne i procent obciazenia dnia.
CREATE OR ALTER VIEW dbo.vw_ObciazenieMocy
AS
SELECT
    k.Data,
    k.DostepneRbh,
    x.PodZamowienia                                 AS RbhPodZamowienia,
    x.NaMagazyn                                     AS RbhNaMagazyn,
    k.DostepneRbh - x.PodZamowienia - x.NaMagazyn   AS WolneRbh,
    CAST(100.0 * (x.PodZamowienia + x.NaMagazyn) / NULLIF(k.DostepneRbh, 0) AS decimal(5,1)) AS ObciazenieProc,
    k.Uwagi
FROM dbo.KalendarzProdukcji k
CROSS APPLY (
    SELECT ISNULL(SUM(CASE WHEN z.ZamowienieID IS NOT NULL THEN pp.PrzydzieloneRbh END), 0) AS PodZamowienia,
           ISNULL(SUM(CASE WHEN z.ZamowienieID IS NULL     THEN pp.PrzydzieloneRbh END), 0) AS NaMagazyn
    FROM dbo.PlanProdukcji pp
    JOIN dbo.ZleceniaProdukcyjne z ON z.ZlecenieID = pp.ZlecenieID
    WHERE pp.Data = k.Data
) x;
GO

-- vw_DecyzjeRealizacji
-- Wynik systemu decyzji z p. 1.3 dla pozycji otwartych zamowien.
CREATE OR ALTER VIEW dbo.vw_DecyzjeRealizacji
AS
SELECT
    z.ZamowienieID,
    pz.ProduktID,
    p.Nazwa              AS Produkt,
    z.WymaganyTermin,
    DATEDIFF(day, CAST(z.DataZlozenia AS date), z.WymaganyTermin) AS DniOdZlozeniaDoTerminu,
    pz.Ilosc,
    pz.IloscZMagazynu,
    pz.IloscDoProdukcji,
    CASE
        WHEN pz.IloscDoProdukcji = 0 THEN 'Z MAGAZYNU'
        WHEN pz.IloscZMagazynu = 0   THEN 'PRODUKCJA'
        ELSE 'CZESC Z MAGAZYNU, RESZTA PRODUKCJA'
    END                  AS Decyzja
FROM dbo.Zamowienia z
JOIN dbo.PozycjeZamowienia pz ON pz.ZamowienieID = z.ZamowienieID
JOIN dbo.Produkty p           ON p.ProduktID = pz.ProduktID
WHERE z.Status NOT IN ('WYSLANE', 'ANULOWANE');
GO

-- vw_PilnoscZamowien
-- Dni do terminu, zapas miedzy terminem planowanym a wymaganym i ocena pilnosci otwartych zamowien.
CREATE OR ALTER VIEW dbo.vw_PilnoscZamowien
AS
SELECT
    z.ZamowienieID,
    z.KlientID,
    z.Status,
    z.WymaganyTermin,
    z.PlanowanyTermin,
    DATEDIFF(day, CAST(GETDATE() AS date), z.WymaganyTermin) AS DniDoTerminu,
    DATEDIFF(day, z.PlanowanyTermin, z.WymaganyTermin)       AS ZapasDni,
    pr.OtwarteZlecenia,
    CASE
        WHEN z.WymaganyTermin < CAST(GETDATE() AS date)     THEN 'PO TERMINIE'
        WHEN pr.OstatniKoniec < CAST(GETDATE() AS date)     THEN 'PRODUKCJA OPOZNIONA'
        WHEN z.WymaganyTermin IS NULL                       THEN 'BEZ TERMINU'
        WHEN DATEDIFF(day, CAST(GETDATE() AS date), z.WymaganyTermin) >= u.DniDalekiTermin THEN 'ODLEGLE'
        WHEN DATEDIFF(day, z.PlanowanyTermin, z.WymaganyTermin) <= 2 THEN 'PILNE'
        ELSE 'W NORMIE'
    END AS Pilnosc
FROM dbo.Zamowienia z
CROSS JOIN dbo.Ustawienia u
CROSS APPLY (
    SELECT COUNT(*) AS OtwarteZlecenia, MAX(zp.PlanowanyKoniec) AS OstatniKoniec
    FROM dbo.ZleceniaProdukcyjne zp
    WHERE zp.ZamowienieID = z.ZamowienieID AND zp.Status IN ('ZAPLANOWANE', 'W_TOKU')
) pr
WHERE z.Status NOT IN ('WYSLANE', 'ANULOWANE');
GO