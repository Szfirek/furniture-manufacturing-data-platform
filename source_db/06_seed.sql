-- 06_seed.sql - Jednorazowe zatowarowanie fabryki i slownikow przed startem
-- Kolejnosc zasilania zgodna z kluczami obcymi i triggerami schematu bazy.
-- =============================================================================

SET NOCOUNT ON;
SET XACT_ABORT ON;

BEGIN TRY
    BEGIN TRANSACTION;


    IF NOT EXISTS (SELECT 1 FROM dbo.Ustawienia WHERE UstawienieID = 1)
        INSERT INTO dbo.Ustawienia (UstawienieID, StawkaRbh, MaxRabat, DniDalekiTermin)
        VALUES (1, 60.00, 0.300, 30);

 
    INSERT INTO dbo.Kraje (KodISO, Nazwa)
    SELECT v.KodISO, v.Nazwa
    FROM (VALUES
        ('PL', N'Polska'),
        ('DE', N'Niemcy'),
        ('CZ', N'Czechy'),
        ('SK', N'Słowacja'),
        ('AT', N'Austria'),
        ('LT', N'Litwa')
    ) AS v(KodISO, Nazwa)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.Kraje k WHERE k.KodISO = v.KodISO);

    INSERT INTO dbo.MetodyPlatnosci (Nazwa, CzyOdroczona)
    SELECT v.Nazwa, v.CzyOdroczona
    FROM (VALUES
        (N'BLIK', 0),
        (N'Karta płatnicza', 0),
        (N'Przelew tradycyjny', 0),
        (N'Przelew ekspresowy', 0),
        (N'Faktura 14 dni', 1),
        (N'Faktura 30 dni', 1)
    ) AS v(Nazwa, CzyOdroczona)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.MetodyPlatnosci m WHERE m.Nazwa = v.Nazwa);

    INSERT INTO dbo.TypyCzesci (Nazwa, RbhNaSztuke)
    SELECT v.Nazwa, v.RbhNaSztuke
    FROM (VALUES
        (N'metal', 0.150),
        (N'tworzywo', 0.100),
        (N'element łączący', 0.005)
    ) AS v(Nazwa, RbhNaSztuke)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.TypyCzesci t WHERE t.Nazwa = v.Nazwa);


    INSERT INTO dbo.Czesci (TypCzesciID, Nazwa, KosztJednostkowy)
    SELECT t.TypCzesciID, v.Nazwa, v.KosztJednostkowy
    FROM (VALUES
        (N'metal', N'Stelaż stalowy biurka 120-160', 110.00),
        (N'metal', N'Stelaż stalowy biurka XL/narożny', 155.00),
        (N'metal', N'Stelaż elektryczny z silnikiem', 340.00),
        (N'metal', N'Rama stalowa stołu', 170.00),
        (N'metal', N'Podstawa jezdna pięcioramienna stalowa', 65.00),
        (N'metal', N'Siłownik gazowy klasy 4', 45.00),
        (N'metal', N'Mechanizm odchylania Multiblock', 75.00),
        (N'metal', N'Rama oparcia fotela stalowa', 85.00),
        (N'metal', N'Kolumna jezdna stojaka z ramą', 160.00),
        (N'metal', N'Uchwyt montażowy VESA / projektora', 55.00),
        (N'metal', N'Szyna wzmacniająca podblatowa', 28.00),
        (N'tworzywo', N'Blat laminowany 120x60', 115.00),
        (N'tworzywo', N'Blat laminowany 160x80', 165.00),
        (N'tworzywo', N'Blat gamingowy karbonowy 140x70', 185.00),
        (N'tworzywo', N'Blat gamingowy karbonowy 160x80', 215.00),
        (N'tworzywo', N'Blat stołu konferencyjnego 220x100', 290.00),
        (N'tworzywo', N'Siedzisko piankowe tapicerowane', 70.00),
        (N'tworzywo', N'Oparcie z siatki ergonomicznej', 65.00),
        (N'tworzywo', N'Oparcie kubełkowe z ekoskóry', 135.00),
        (N'tworzywo', N'Podłokietnik regulowany 3D', 32.00),
        (N'tworzywo', N'Kółko poliuretanowe z hamulcem', 12.00),
        (N'tworzywo', N'Kółko meblowe zwykłe', 8.00),
        (N'tworzywo', N'Przelotka kablowa z organizerem', 15.00),
        (N'tworzywo', N'Panel interaktywny dotykowy 75 cali', 1450.00),
        (N'tworzywo', N'Taśma LED RGB z kontrolerem', 45.00),
        (N'tworzywo', N'Półka z tworzywa pod projektor', 42.00),
        (N'element łączący', N'Śruba imbusowa M6', 0.60),
        (N'element łączący', N'Śruba montażowa M8', 0.90),
        (N'element łączący', N'Nakrętka samokontrująca M8', 0.50),
        (N'element łączący', N'Wkręt do drewna 4x30', 0.35),
        (N'element łączący', N'Kątownik łączący ze śrubami', 4.50),
        (N'element łączący', N'Zestaw zaślepek i podkładek', 3.00)
    ) AS v(TypNazwa, Nazwa, KosztJednostkowy)
    JOIN dbo.TypyCzesci t ON t.Nazwa = v.TypNazwa
    WHERE NOT EXISTS (SELECT 1 FROM dbo.Czesci c WHERE c.Nazwa = v.Nazwa);


    INSERT INTO dbo.Kategorie (Nazwa, Opis, Aktywny)
    SELECT v.Nazwa, v.Opis, 1
    FROM (VALUES
        (N'Krzesła komputerowe', N'Lekkie i ergonomiczne krzesła obrotowe do stanowisk komputerowych i pracowni.'),
        (N'Biurka biurowe', N'Klasyczne oraz regulowane biurka do pracy biurowej i home office.'),
        (N'Biurka gamingowe', N'Wytrzymałe biurka dla graczy z wykończeniem karbonowym i podświetleniem LED.'),
        (N'Stoły konferencyjne', N'Duże stoły komputerowe, edukacyjne i konferencyjne dla firm oraz szkół.'),
        (N'Fotele biurowe i gamingowe', N'Zaawansowane fotele ergonomiczne i kubełkowe do wielogodzinnej pracy i gry.'),
        (N'Stojaki i tablice interaktywne', N'Mobilne stojaki na projektory, ekrany oraz tablice interaktywne do sal.')
    ) AS v(Nazwa, Opis)
    WHERE NOT EXISTS (SELECT 1 FROM dbo.Kategorie k WHERE k.Nazwa = v.Nazwa);

    INSERT INTO dbo.Produkty (KategoriaID, Nazwa, Opis, CenaKatalogowa, CzasMontazuRbh, Aktywny)
    SELECT k.KategoriaID, v.Nazwa, v.Opis, v.CenaKatalogowa, v.CzasMontazuRbh, 1
    FROM (VALUES
        (N'Krzesła komputerowe', N'Krzesło komputerowe Basic', N'Proste krzesło obrotowe z regulacją wysokości do sal komputerowych i biur.', 499.00, 0.40),
        (N'Krzesła komputerowe', N'Krzesło komputerowe ErgoMesh', N'Ergonomiczne krzesło z przewiewnym oparciem z siatki, mechanizmem odchylania i podłokietnikami 3D.', 799.00, 0.55),
        (N'Krzesła komputerowe', N'Krzesło komputerowe Compact', N'Kompaktowe krzesło biurowe na cichych kółkach poliuretanowych do mniejszych stanowisk.', 589.00, 0.45),
        (N'Biurka biurowe', N'Biurko biurowe Classic 120', N'Uniwersalne biurko 120x60 cm ze stalowym stelażem i przelotką kablową.', 599.00, 0.50),
        (N'Biurka biurowe', N'Biurko biurowe Office 160', N'Przestronne biurko 160x80 cm ze wzmocnioną konstrukcją pod dwa monitory.', 789.00, 0.65),
        (N'Biurka biurowe', N'Biurko narożne WorkStation', N'Duże biurko narożne z dwoma blatami roboczymi i rozbudowanym prowadzeniem kabli.', 1199.00, 1.00),
        (N'Biurka biurowe', N'Biurko z regulacją wysokości LiftPro', N'Biurko elektryczne 160x80 cm umożliwiające pracę na siedząco i stojąco.', 1399.00, 0.90),
        (N'Biurka gamingowe', N'Biurko gamingowe Cyber 140', N'Biurko dla graczy 140x70 cm z powłoką karbonową i organizerem przewodów.', 849.00, 0.65),
        (N'Biurka gamingowe', N'Biurko gamingowe ProRGB 160', N'Szerokie biurko gamingowe 160x80 cm z podświetleniem RGB i podwójnym wzmocnieniem blatu.', 1049.00, 0.75),
        (N'Biurka gamingowe', N'Biurko gamingowe Arena XL 180', N'Flagowe biurko gamingowe z elektryczną regulacją wysokości i podwójnym podświetleniem RGB.', 1699.00, 1.05),
        (N'Stoły konferencyjne', N'Stół komputerowy Edu 180', N'Dwuosobowy stół komputerowy do pracowni szkolnych i sal szkoleniowych.', 989.00, 0.75),
        (N'Stoły konferencyjne', N'Stół konferencyjny Team 220', N'Duży stół 220x100 cm do sal konferencyjnych z czterema przelotkami kablowymi.', 1499.00, 1.10),
        (N'Stoły konferencyjne', N'Stół modułowy Lab 140', N'Mobilny stół warsztatowo-komputerowy na kółkach z blokadą do laboratoriów i biur.', 1099.00, 0.80),
        (N'Fotele biurowe i gamingowe', N'Fotel biurowy Manager', N'Wygodny fotel gabinetowy ze stalową ramą, mechanizmem Multiblock i podłokietnikami 3D.', 1099.00, 0.70),
        (N'Fotele biurowe i gamingowe', N'Fotel biurowy ErgoMax', N'Zaawansowany fotel ergonomiczny dla programistów z kubełkowym podparciem pleców.', 1299.00, 0.80),
        (N'Fotele biurowe i gamingowe', N'Fotel gamingowy Racer S', N'Kubełkowy fotel gamingowy z ekoskóry z regulacją odchylenia i podłokietnikami 3D.', 1149.00, 0.75),
        (N'Fotele biurowe i gamingowe', N'Fotel gamingowy Titan Pro', N'Wzmocniony fotel gamingowy z oświetleniem RGB, cichymi kółkami i stalowym szkieletem.', 1449.00, 0.85),
        (N'Stojaki i tablice interaktywne', N'Stojak mobilny na projektor ProjStand', N'Ruchomy stojak na projektor i laptop z dwiema półkami oraz blokowanymi kółkami.', 799.00, 0.60),
        (N'Stojaki i tablice interaktywne', N'Stojak mobilny na monitor TV-Roll', N'Wózek jezdny do monitorów wielkoformatowych i ekranów prezentacyjnych z półką na sprzęt.', 949.00, 0.70),
        (N'Stojaki i tablice interaktywne', N'Tablica interaktywna mobilna SmartBoard 75', N'Kompletna mobilna tablica interaktywna 75 cali na jezdnym stelażu z półką na akcesoria.', 3499.00, 1.40)
    ) AS v(KategoriaNazwa, Nazwa, Opis, CenaKatalogowa, CzasMontazuRbh)
    JOIN dbo.Kategorie k ON k.Nazwa = v.KategoriaNazwa
    WHERE NOT EXISTS (SELECT 1 FROM dbo.Produkty p WHERE p.Nazwa = v.Nazwa);


    UPDATE m
    SET m.StanFizyczny  = v.StanFizyczny,
        m.StanMinimalny = v.StanMinimalny
    FROM dbo.MagazynProduktow m
    JOIN dbo.Produkty p ON p.ProduktID = m.ProduktID
    JOIN (VALUES
        (N'Krzesło komputerowe Basic', 28, 6),
        (N'Krzesło komputerowe ErgoMesh', 22, 5),
        (N'Krzesło komputerowe Compact', 25, 5),
        (N'Biurko biurowe Classic 120', 24, 5),
        (N'Biurko biurowe Office 160', 20, 5),
        (N'Biurko narożne WorkStation', 14, 4),
        (N'Biurko z regulacją wysokości LiftPro', 16, 4),
        (N'Biurko gamingowe Cyber 140', 22, 5),
        (N'Biurko gamingowe ProRGB 160', 18, 5),
        (N'Biurko gamingowe Arena XL 180', 12, 4),
        (N'Stół komputerowy Edu 180', 18, 5),
        (N'Stół konferencyjny Team 220', 12, 4),
        (N'Stół modułowy Lab 140', 15, 5),
        (N'Fotel biurowy Manager', 20, 5),
        (N'Fotel biurowy ErgoMax', 16, 5),
        (N'Fotel gamingowy Racer S', 24, 6),
        (N'Fotel gamingowy Titan Pro', 18, 5),
        (N'Stojak mobilny na projektor ProjStand', 15, 5),
        (N'Stojak mobilny na monitor TV-Roll', 14, 4),
        (N'Tablica interaktywna mobilna SmartBoard 75', 10, 3)
    ) AS v(Nazwa, StanFizyczny, StanMinimalny) ON v.Nazwa = p.Nazwa
    WHERE m.StanFizyczny = 0 AND m.Zarezerwowane = 0;


    INSERT INTO dbo.SkladProduktu (ProduktID, CzescID, Ilosc)
    SELECT p.ProduktID, c.CzescID, v.Ilosc
    FROM (VALUES
        (N'Krzesło komputerowe Basic', N'Podstawa jezdna pięcioramienna stalowa', 1),
        (N'Krzesło komputerowe Basic', N'Siłownik gazowy klasy 4', 1),
        (N'Krzesło komputerowe Basic', N'Siedzisko piankowe tapicerowane', 1),
        (N'Krzesło komputerowe Basic', N'Oparcie z siatki ergonomicznej', 1),
        (N'Krzesło komputerowe Basic', N'Kółko meblowe zwykłe', 5),
        (N'Krzesło komputerowe Basic', N'Śruba imbusowa M6', 8),
        (N'Krzesło komputerowe Basic', N'Zestaw zaślepek i podkładek', 1),
        (N'Krzesło komputerowe ErgoMesh', N'Podstawa jezdna pięcioramienna stalowa', 1),
        (N'Krzesło komputerowe ErgoMesh', N'Siłownik gazowy klasy 4', 1),
        (N'Krzesło komputerowe ErgoMesh', N'Mechanizm odchylania Multiblock', 1),
        (N'Krzesło komputerowe ErgoMesh', N'Siedzisko piankowe tapicerowane', 1),
        (N'Krzesło komputerowe ErgoMesh', N'Oparcie z siatki ergonomicznej', 1),
        (N'Krzesło komputerowe ErgoMesh', N'Podłokietnik regulowany 3D', 2),
        (N'Krzesło komputerowe ErgoMesh', N'Kółko poliuretanowe z hamulcem', 5),
        (N'Krzesło komputerowe ErgoMesh', N'Śruba imbusowa M6', 12),
        (N'Krzesło komputerowe ErgoMesh', N'Zestaw zaślepek i podkładek', 1),
        (N'Krzesło komputerowe Compact', N'Podstawa jezdna pięcioramienna stalowa', 1),
        (N'Krzesło komputerowe Compact', N'Siłownik gazowy klasy 4', 1),
        (N'Krzesło komputerowe Compact', N'Siedzisko piankowe tapicerowane', 1),
        (N'Krzesło komputerowe Compact', N'Oparcie z siatki ergonomicznej', 1),
        (N'Krzesło komputerowe Compact', N'Podłokietnik regulowany 3D', 2),
        (N'Krzesło komputerowe Compact', N'Kółko poliuretanowe z hamulcem', 5),
        (N'Krzesło komputerowe Compact', N'Śruba imbusowa M6', 10),
        (N'Biurko biurowe Classic 120', N'Stelaż stalowy biurka 120-160', 1),
        (N'Biurko biurowe Classic 120', N'Blat laminowany 120x60', 1),
        (N'Biurko biurowe Classic 120', N'Przelotka kablowa z organizerem', 1),
        (N'Biurko biurowe Classic 120', N'Wkręt do drewna 4x30', 12),
        (N'Biurko biurowe Classic 120', N'Śruba montażowa M8', 8),
        (N'Biurko biurowe Classic 120', N'Zestaw zaślepek i podkładek', 1),
        (N'Biurko biurowe Office 160', N'Stelaż stalowy biurka 120-160', 1),
        (N'Biurko biurowe Office 160', N'Szyna wzmacniająca podblatowa', 2),
        (N'Biurko biurowe Office 160', N'Blat laminowany 160x80', 1),
        (N'Biurko biurowe Office 160', N'Przelotka kablowa z organizerem', 2),
        (N'Biurko biurowe Office 160', N'Wkręt do drewna 4x30', 16),
        (N'Biurko biurowe Office 160', N'Śruba montażowa M8', 10),
        (N'Biurko biurowe Office 160', N'Zestaw zaślepek i podkładek', 1),
        (N'Biurko narożne WorkStation', N'Stelaż stalowy biurka XL/narożny', 1),
        (N'Biurko narożne WorkStation', N'Szyna wzmacniająca podblatowa', 2),
        (N'Biurko narożne WorkStation', N'Blat laminowany 160x80', 1),
        (N'Biurko narożne WorkStation', N'Blat laminowany 120x60', 1),
        (N'Biurko narożne WorkStation', N'Przelotka kablowa z organizerem', 2),
        (N'Biurko narożne WorkStation', N'Kątownik łączący ze śrubami', 4),
        (N'Biurko narożne WorkStation', N'Wkręt do drewna 4x30', 24),
        (N'Biurko narożne WorkStation', N'Śruba montażowa M8', 12),
        (N'Biurko z regulacją wysokości LiftPro', N'Stelaż elektryczny z silnikiem', 1),
        (N'Biurko z regulacją wysokości LiftPro', N'Szyna wzmacniająca podblatowa', 1),
        (N'Biurko z regulacją wysokości LiftPro', N'Blat laminowany 160x80', 1),
        (N'Biurko z regulacją wysokości LiftPro', N'Przelotka kablowa z organizerem', 2),
        (N'Biurko z regulacją wysokości LiftPro', N'Wkręt do drewna 4x30', 16),
        (N'Biurko z regulacją wysokości LiftPro', N'Śruba montażowa M8', 12),
        (N'Biurko z regulacją wysokości LiftPro', N'Zestaw zaślepek i podkładek', 1),
        (N'Biurko gamingowe Cyber 140', N'Stelaż stalowy biurka 120-160', 1),
        (N'Biurko gamingowe Cyber 140', N'Szyna wzmacniająca podblatowa', 1),
        (N'Biurko gamingowe Cyber 140', N'Blat gamingowy karbonowy 140x70', 1),
        (N'Biurko gamingowe Cyber 140', N'Przelotka kablowa z organizerem', 2),
        (N'Biurko gamingowe Cyber 140', N'Taśma LED RGB z kontrolerem', 1),
        (N'Biurko gamingowe Cyber 140', N'Wkręt do drewna 4x30', 14),
        (N'Biurko gamingowe Cyber 140', N'Śruba montażowa M8', 10),
        (N'Biurko gamingowe ProRGB 160', N'Stelaż stalowy biurka 120-160', 1),
        (N'Biurko gamingowe ProRGB 160', N'Szyna wzmacniająca podblatowa', 2),
        (N'Biurko gamingowe ProRGB 160', N'Blat gamingowy karbonowy 160x80', 1),
        (N'Biurko gamingowe ProRGB 160', N'Przelotka kablowa z organizerem', 2),
        (N'Biurko gamingowe ProRGB 160', N'Taśma LED RGB z kontrolerem', 1),
        (N'Biurko gamingowe ProRGB 160', N'Wkręt do drewna 4x30', 16),
        (N'Biurko gamingowe ProRGB 160', N'Śruba montażowa M8', 12),
        (N'Biurko gamingowe ProRGB 160', N'Zestaw zaślepek i podkładek', 1),
        (N'Biurko gamingowe Arena XL 180', N'Stelaż elektryczny z silnikiem', 1),
        (N'Biurko gamingowe Arena XL 180', N'Szyna wzmacniająca podblatowa', 2),
        (N'Biurko gamingowe Arena XL 180', N'Blat gamingowy karbonowy 160x80', 1),
        (N'Biurko gamingowe Arena XL 180', N'Przelotka kablowa z organizerem', 2),
        (N'Biurko gamingowe Arena XL 180', N'Taśma LED RGB z kontrolerem', 2),
        (N'Biurko gamingowe Arena XL 180', N'Uchwyt montażowy VESA / projektora', 1),
        (N'Biurko gamingowe Arena XL 180', N'Wkręt do drewna 4x30', 18),
        (N'Biurko gamingowe Arena XL 180', N'Śruba montażowa M8', 12),
        (N'Stół komputerowy Edu 180', N'Rama stalowa stołu', 1),
        (N'Stół komputerowy Edu 180', N'Szyna wzmacniająca podblatowa', 2),
        (N'Stół komputerowy Edu 180', N'Blat laminowany 160x80', 1),
        (N'Stół komputerowy Edu 180', N'Przelotka kablowa z organizerem', 2),
        (N'Stół komputerowy Edu 180', N'Wkręt do drewna 4x30', 16),
        (N'Stół komputerowy Edu 180', N'Śruba montażowa M8', 12),
        (N'Stół komputerowy Edu 180', N'Nakrętka samokontrująca M8', 12),
        (N'Stół konferencyjny Team 220', N'Rama stalowa stołu', 1),
        (N'Stół konferencyjny Team 220', N'Szyna wzmacniająca podblatowa', 3),
        (N'Stół konferencyjny Team 220', N'Blat stołu konferencyjnego 220x100', 1),
        (N'Stół konferencyjny Team 220', N'Przelotka kablowa z organizerem', 4),
        (N'Stół konferencyjny Team 220', N'Kątownik łączący ze śrubami', 4),
        (N'Stół konferencyjny Team 220', N'Wkręt do drewna 4x30', 24),
        (N'Stół konferencyjny Team 220', N'Śruba montażowa M8', 16),
        (N'Stół konferencyjny Team 220', N'Nakrętka samokontrująca M8', 16),
        (N'Stół modułowy Lab 140', N'Rama stalowa stołu', 1),
        (N'Stół modułowy Lab 140', N'Blat laminowany 160x80', 1),
        (N'Stół modułowy Lab 140', N'Kółko poliuretanowe z hamulcem', 4),
        (N'Stół modułowy Lab 140', N'Przelotka kablowa z organizerem', 2),
        (N'Stół modułowy Lab 140', N'Kątownik łączący ze śrubami', 4),
        (N'Stół modułowy Lab 140', N'Śruba montażowa M8', 12),
        (N'Stół modułowy Lab 140', N'Nakrętka samokontrująca M8', 12),
        (N'Fotel biurowy Manager', N'Podstawa jezdna pięcioramienna stalowa', 1),
        (N'Fotel biurowy Manager', N'Siłownik gazowy klasy 4', 1),
        (N'Fotel biurowy Manager', N'Mechanizm odchylania Multiblock', 1),
        (N'Fotel biurowy Manager', N'Rama oparcia fotela stalowa', 1),
        (N'Fotel biurowy Manager', N'Siedzisko piankowe tapicerowane', 1),
        (N'Fotel biurowy Manager', N'Oparcie z siatki ergonomicznej', 1),
        (N'Fotel biurowy Manager', N'Podłokietnik regulowany 3D', 2),
        (N'Fotel biurowy Manager', N'Kółko poliuretanowe z hamulcem', 5),
        (N'Fotel biurowy Manager', N'Śruba imbusowa M6', 14),
        (N'Fotel biurowy Manager', N'Zestaw zaślepek i podkładek', 1),
        (N'Fotel biurowy ErgoMax', N'Podstawa jezdna pięcioramienna stalowa', 1),
        (N'Fotel biurowy ErgoMax', N'Siłownik gazowy klasy 4', 1),
        (N'Fotel biurowy ErgoMax', N'Mechanizm odchylania Multiblock', 1),
        (N'Fotel biurowy ErgoMax', N'Rama oparcia fotela stalowa', 1),
        (N'Fotel biurowy ErgoMax', N'Siedzisko piankowe tapicerowane', 1),
        (N'Fotel biurowy ErgoMax', N'Oparcie kubełkowe z ekoskóry', 1),
        (N'Fotel biurowy ErgoMax', N'Podłokietnik regulowany 3D', 2),
        (N'Fotel biurowy ErgoMax', N'Kółko poliuretanowe z hamulcem', 5),
        (N'Fotel biurowy ErgoMax', N'Śruba imbusowa M6', 16),
        (N'Fotel biurowy ErgoMax', N'Zestaw zaślepek i podkładek', 1),
        (N'Fotel gamingowy Racer S', N'Podstawa jezdna pięcioramienna stalowa', 1),
        (N'Fotel gamingowy Racer S', N'Siłownik gazowy klasy 4', 1),
        (N'Fotel gamingowy Racer S', N'Mechanizm odchylania Multiblock', 1),
        (N'Fotel gamingowy Racer S', N'Rama oparcia fotela stalowa', 1),
        (N'Fotel gamingowy Racer S', N'Siedzisko piankowe tapicerowane', 1),
        (N'Fotel gamingowy Racer S', N'Oparcie kubełkowe z ekoskóry', 1),
        (N'Fotel gamingowy Racer S', N'Podłokietnik regulowany 3D', 2),
        (N'Fotel gamingowy Racer S', N'Kółko meblowe zwykłe', 5),
        (N'Fotel gamingowy Racer S', N'Śruba imbusowa M6', 14),
        (N'Fotel gamingowy Titan Pro', N'Podstawa jezdna pięcioramienna stalowa', 1),
        (N'Fotel gamingowy Titan Pro', N'Siłownik gazowy klasy 4', 1),
        (N'Fotel gamingowy Titan Pro', N'Mechanizm odchylania Multiblock', 1),
        (N'Fotel gamingowy Titan Pro', N'Rama oparcia fotela stalowa', 1),
        (N'Fotel gamingowy Titan Pro', N'Siedzisko piankowe tapicerowane', 1),
        (N'Fotel gamingowy Titan Pro', N'Oparcie kubełkowe z ekoskóry', 1),
        (N'Fotel gamingowy Titan Pro', N'Podłokietnik regulowany 3D', 2),
        (N'Fotel gamingowy Titan Pro', N'Kółko poliuretanowe z hamulcem', 5),
        (N'Fotel gamingowy Titan Pro', N'Taśma LED RGB z kontrolerem', 1),
        (N'Fotel gamingowy Titan Pro', N'Śruba imbusowa M6', 16),
        (N'Fotel gamingowy Titan Pro', N'Zestaw zaślepek i podkładek', 1),
        (N'Stojak mobilny na projektor ProjStand', N'Kolumna jezdna stojaka z ramą', 1),
        (N'Stojak mobilny na projektor ProjStand', N'Uchwyt montażowy VESA / projektora', 1),
        (N'Stojak mobilny na projektor ProjStand', N'Półka z tworzywa pod projektor', 2),
        (N'Stojak mobilny na projektor ProjStand', N'Kółko poliuretanowe z hamulcem', 4),
        (N'Stojak mobilny na projektor ProjStand', N'Śruba montażowa M8', 10),
        (N'Stojak mobilny na projektor ProjStand', N'Nakrętka samokontrująca M8', 10),
        (N'Stojak mobilny na projektor ProjStand', N'Zestaw zaślepek i podkładek', 1),
        (N'Stojak mobilny na monitor TV-Roll', N'Kolumna jezdna stojaka z ramą', 1),
        (N'Stojak mobilny na monitor TV-Roll', N'Uchwyt montażowy VESA / projektora', 2),
        (N'Stojak mobilny na monitor TV-Roll', N'Półka z tworzywa pod projektor', 1),
        (N'Stojak mobilny na monitor TV-Roll', N'Kółko poliuretanowe z hamulcem', 4),
        (N'Stojak mobilny na monitor TV-Roll', N'Kątownik łączący ze śrubami', 2),
        (N'Stojak mobilny na monitor TV-Roll', N'Śruba montażowa M8', 12),
        (N'Stojak mobilny na monitor TV-Roll', N'Nakrętka samokontrująca M8', 12),
        (N'Tablica interaktywna mobilna SmartBoard 75', N'Kolumna jezdna stojaka z ramą', 1),
        (N'Tablica interaktywna mobilna SmartBoard 75', N'Uchwyt montażowy VESA / projektora', 2),
        (N'Tablica interaktywna mobilna SmartBoard 75', N'Panel interaktywny dotykowy 75 cali', 1),
        (N'Tablica interaktywna mobilna SmartBoard 75', N'Półka z tworzywa pod projektor', 1),
        (N'Tablica interaktywna mobilna SmartBoard 75', N'Kółko poliuretanowe z hamulcem', 4),
        (N'Tablica interaktywna mobilna SmartBoard 75', N'Kątownik łączący ze śrubami', 4),
        (N'Tablica interaktywna mobilna SmartBoard 75', N'Śruba montażowa M8', 16),
        (N'Tablica interaktywna mobilna SmartBoard 75', N'Nakrętka samokontrująca M8', 16),
        (N'Tablica interaktywna mobilna SmartBoard 75', N'Zestaw zaślepek i podkładek', 1)
    ) AS v(ProduktNazwa, CzescNazwa, Ilosc)
    JOIN dbo.Produkty p ON p.Nazwa = v.ProduktNazwa
    JOIN dbo.Czesci c   ON c.Nazwa = v.CzescNazwa
    WHERE NOT EXISTS (
        SELECT 1 FROM dbo.SkladProduktu s
        WHERE s.ProduktID = p.ProduktID AND s.CzescID = c.CzescID
    );


    DECLARE @Od date = DATEADD(year, -1, CAST(GETDATE() AS date)),
            @Do date = DATEADD(month, 6, CAST(GETDATE() AS date));

    EXEC dbo.usp_UzupelnijKalendarz
         @Od          = @Od,
         @Do          = @Do,
         @RbhDziennie = 48.00;

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
GO