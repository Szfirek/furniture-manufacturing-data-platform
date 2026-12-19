SET NOCOUNT ON;
SET XACT_ABORT OFF;

DECLARE @Wyniki TABLE (
    Nr        int           PRIMARY KEY,
    Test      nvarchar(100) NOT NULL,
    Status    varchar(4)    NOT NULL,
    Szczegoly nvarchar(400) NULL
);

DECLARE
    @Dzis            date = CAST(GETDATE() AS date),
    @Data            date,
    @TypCzesciID     int,
    @CzescID         int,
    @KatID           int,
    @KatNieaktID     int,
    @ProdID          int,
    @ProdNieaktID    int,
    @ProdZNieaktID   int,
    @KlientID        int,
    @AdresID         int,
    @MetodaPrzelewID int,
    @MetodaOdroczID  int,
    @ZamOdlegleID    int,
    @ZamZwykleID     int,
    @ZamNierealneID  int,
    @ZamPilneID      int,
    @ZamSprawdzID    int,
    @ZamOdroczoneID  int,
    @ZamTmpID        int,
    @ZlecID          int,
    @PlanTermin      date,
    @Koniec          date,
    @Ret             int,
    @Koszt           decimal(10,2),
    @Rbh             decimal(8,3),
    @CzyGlowny       bit,
    @IlMag           int,
    @IlProd          int,
    @StanFiz         int,
    @Zarez           int,
    @Dost            int,
    @PrzedZam        int,
    @PoZam           int,
    @PrzedZlec       int,
    @PoZlec          int,
    @PrzedRez        int,
    @PoRez           int,
    @StatusZam       varchar(20),
    @StatusZlec      varchar(20),
    @IlePlan         int,
    @Popyt           int,
    @Potrzeba        int,
    @IloscMag        int,
    @Cnt             int,
    @ErrNum          int,
    @ErrMsg          nvarchar(4000);

DECLARE @Pozycje dbo.TypPozycje;


BEGIN TRANSACTION;
BEGIN TRY
    -- Setup bazowy (stawka 50 zł/Rbh, 2 części po 10 zł i 0.25 Rbh + 0.50 Rbh montażu = 70 zł i 1 Rbh)
    IF EXISTS (SELECT 1 FROM dbo.Ustawienia WHERE UstawienieID = 1)
        UPDATE dbo.Ustawienia SET StawkaRbh = 50.00, MaxRabat = 0.300, DniDalekiTermin = 30 WHERE UstawienieID = 1;
    ELSE
        INSERT INTO dbo.Ustawienia (UstawienieID, StawkaRbh, MaxRabat, DniDalekiTermin) VALUES (1, 50.00, 0.300, 30);

    IF NOT EXISTS (SELECT 1 FROM dbo.Kraje WHERE KodISO = 'PL')
        INSERT INTO dbo.Kraje (KodISO, Nazwa) VALUES ('PL', N'Polska');

    INSERT INTO dbo.MetodyPlatnosci (Nazwa, CzyOdroczona) VALUES (N'TEST_Przelew', 0);
    SET @MetodaPrzelewID = SCOPE_IDENTITY();

    INSERT INTO dbo.MetodyPlatnosci (Nazwa, CzyOdroczona) VALUES (N'TEST_Faktura14', 1);
    SET @MetodaOdroczID = SCOPE_IDENTITY();

    INSERT INTO dbo.TypyCzesci (Nazwa, RbhNaSztuke) VALUES (N'TEST_Metal', 0.250);
    SET @TypCzesciID = SCOPE_IDENTITY();

    INSERT INTO dbo.Czesci (TypCzesciID, Nazwa, KosztJednostkowy) VALUES (@TypCzesciID, N'TEST_Stelaz', 10.00);
    SET @CzescID = SCOPE_IDENTITY();

    INSERT INTO dbo.Kategorie (Nazwa, Aktywny) VALUES (N'TEST_Krzesla', 1);
    SET @KatID = SCOPE_IDENTITY();

    INSERT INTO dbo.Produkty (KategoriaID, Nazwa, CenaKatalogowa, CzasMontazuRbh, Aktywny)
    VALUES (@KatID, N'TEST_Krzeslo', 150.00, 0.50, 1);
    SET @ProdID = SCOPE_IDENTITY();

    INSERT INTO dbo.SkladProduktu (ProduktID, CzescID, Ilosc) VALUES (@ProdID, @CzescID, 2);

    -- Kalendarz na 90 dni do przodu po 10 Rbh dziennie (każdy dzień, żeby test działał też w weekendy)
    SET @Data = @Dzis;
    WHILE @Data <= DATEADD(day, 90, @Dzis)
    BEGIN
        IF EXISTS (SELECT 1 FROM dbo.KalendarzProdukcji WHERE Data = @Data)
            UPDATE dbo.KalendarzProdukcji SET DostepneRbh = 10.00 WHERE Data = @Data;
        ELSE
            INSERT INTO dbo.KalendarzProdukcji (Data, DostepneRbh) VALUES (@Data, 10.00);
        SET @Data = DATEADD(day, 1, @Data);
    END;

    -- TEST 1: Trigger TR_Produkty_UtworzStan (nowy produkt dostaje wiersz w magazynie ze stanem 0)
    SELECT @StanFiz = StanFizyczny, @Zarez = Zarezerwowane
    FROM dbo.MagazynProduktow WHERE ProduktID = @ProdID;

    INSERT INTO @Wyniki VALUES (
        1, N'TR_Produkty_UtworzStan (automatyczny stan 0)',
        CASE WHEN @StanFiz = 0 AND @Zarez = 0 THEN 'PASS' ELSE 'FAIL' END,
        CONCAT(N'StanFizyczny=', ISNULL(CAST(@StanFiz AS nvarchar(20)), N'NULL'), N', Zarezerwowane=', ISNULL(CAST(@Zarez AS nvarchar(20)), N'NULL'))
    );

    UPDATE dbo.MagazynProduktow SET StanFizyczny = 20, StanMinimalny = 5 WHERE ProduktID = @ProdID;

    -- TEST 2: Koszt produktu (70 zł) i czas wytworzenia (1 Rbh)
    SELECT @Koszt = KosztWytworzenia, @Rbh = RbhNaSztuke
    FROM dbo.vw_KosztProduktu WHERE ProduktID = @ProdID;

    INSERT INTO @Wyniki VALUES (
        2, N'Koszt i czas produktu (70 zł, 1 Rbh)',
        CASE WHEN @Koszt = 70.00 AND @Rbh = 1.000 THEN 'PASS' ELSE 'FAIL' END,
        CONCAT(N'Koszt=', @Koszt, N' zł, Rbh=', @Rbh)
    );

    -- TEST 3: Klient i pierwszy adres automatycznie jako główny
    EXEC dbo.usp_DodajKlienta
        @TypKlienta = 'F',
        @Email = N'test.szkola@example.com',
        @NazwaFirmy = N'TEST Szkoła Podstawowa nr 5',
        @NIP = '9998887771',
        @KlientID = @KlientID OUTPUT;

    EXEC dbo.usp_DodajAdres
        @KlientID = @KlientID,
        @Ulica = N'Szkolna 5',
        @KodPocztowy = '30-001',
        @Miasto = N'Kraków',
        @KodISO = 'PL',
        @CzyGlowny = 0, 
        @AdresID = @AdresID OUTPUT;

    SELECT @CzyGlowny = CzyGlowny FROM dbo.Adresy WHERE AdresID = @AdresID;

    INSERT INTO @Wyniki VALUES (
        3, N'Pierwszy adres klienta jako główny',
        CASE WHEN @CzyGlowny = 1 THEN 'PASS' ELSE 'FAIL' END,
        CONCAT(N'AdresID=', @AdresID, N', CzyGlowny=', @CzyGlowny)
    );

    -- TEST 4: Termin odległy (10 szt. za 60 dni: 0 z magazynu, 10 z produkcji tuż przed terminem)
    DELETE FROM @Pozycje;
    INSERT INTO @Pozycje VALUES (@ProdID, 10);

    EXEC @Ret = dbo.usp_ZlozZamowienie
        @KlientID = @KlientID,
        @Pozycje = @Pozycje,
        @WymaganyTermin = @Data, 
        @ZamowienieID = @ZamOdlegleID OUTPUT,
        @PlanowanyTermin = @PlanTermin OUTPUT;

    DELETE FROM dbo.ZleceniaProdukcyjne WHERE ZamowienieID = @ZamOdlegleID;
    DELETE FROM dbo.Zamowienia WHERE ZamowienieID = @ZamOdlegleID;
    SET @Data = DATEADD(day, 60, @Dzis);

    EXEC @Ret = dbo.usp_ZlozZamowienie
        @KlientID = @KlientID,
        @Pozycje = @Pozycje,
        @WymaganyTermin = @Data,
        @ZamowienieID = @ZamOdlegleID OUTPUT,
        @PlanowanyTermin = @PlanTermin OUTPUT;

    SELECT @IlMag = IloscZMagazynu, @IlProd = IloscDoProdukcji
    FROM dbo.PozycjeZamowienia WHERE ZamowienieID = @ZamOdlegleID AND ProduktID = @ProdID;

    SELECT @Koniec = PlanowanyKoniec
    FROM dbo.ZleceniaProdukcyjne WHERE ZamowienieID = @ZamOdlegleID AND ProduktID = @ProdID;

    INSERT INTO @Wyniki VALUES (
        4, N'Termin odległy (10 szt. za 60 dni)',
        CASE WHEN @Ret = 0 AND @IlMag = 0 AND @IlProd = 10 AND @Koniec = DATEADD(day, 59, @Dzis) THEN 'PASS' ELSE 'FAIL' END,
        CONCAT(N'Ret=', @Ret, N', ZMag=', @IlMag, N', DoProd=', @IlProd, N', KoniecProd=', @Koniec)
    );

    -- TEST 5: Termin zwykły (25 szt.: 15 z magazynu, 10 z produkcji, zapas minimalny 5 nietknięty)
    DELETE FROM @Pozycje;
    INSERT INTO @Pozycje VALUES (@ProdID, 25);
    SET @Data = DATEADD(day, 10, @Dzis);

    EXEC @Ret = dbo.usp_ZlozZamowienie
        @KlientID = @KlientID,
        @Pozycje = @Pozycje,
        @WymaganyTermin = @Data,
        @ZamowienieID = @ZamZwykleID OUTPUT,
        @PlanowanyTermin = @PlanTermin OUTPUT;

    SELECT @IlMag = IloscZMagazynu, @IlProd = IloscDoProdukcji
    FROM dbo.PozycjeZamowienia WHERE ZamowienieID = @ZamZwykleID AND ProduktID = @ProdID;
    SELECT @Dost = Dostepne FROM dbo.MagazynProduktow WHERE ProduktID = @ProdID;

    INSERT INTO @Wyniki VALUES (
        5, N'Termin zwykły (25 szt.: 15 mag + 10 prod, min nietknięte)',
        CASE WHEN @Ret = 0 AND @IlMag = 15 AND @IlProd = 10 AND @Dost = 5 THEN 'PASS' ELSE 'FAIL' END,
        CONCAT(N'ZMag=', @IlMag, N', DoProd=', @IlProd, N', DostepnePo=', @Dost)
    );

    -- TEST 6: Termin nierealny (12 szt. za 2 dni: odmowa i propozycja terminu za 3 dni)
    DELETE FROM @Pozycje;
    INSERT INTO @Pozycje VALUES (@ProdID, 12);
    SET @Data = DATEADD(day, 2, @Dzis);

    EXEC @Ret = dbo.usp_ZlozZamowienie
        @KlientID = @KlientID,
        @Pozycje = @Pozycje,
        @WymaganyTermin = @Data,
        @ZamowienieID = @ZamNierealneID OUTPUT,
        @PlanowanyTermin = @PlanTermin OUTPUT;

    INSERT INTO @Wyniki VALUES (
        6, N'Termin nierealny (12 szt. za 2 dni -> propozycja za 3 dni)',
        CASE WHEN @Ret = 1 AND @ZamNierealneID IS NULL AND @PlanTermin = DATEADD(day, 3, @Dzis) THEN 'PASS' ELSE 'FAIL' END,
        CONCAT(N'Ret=', @Ret, N', ZamID=', ISNULL(CAST(@ZamNierealneID AS nvarchar(20)), N'NULL'), N', Proponowany=', @PlanTermin)
    );

    -- TEST 7: Termin pilny (12 szt. za 3 dni: 5 ostatnich sztuk z magazynu, 7 z produkcji)
    SET @Data = DATEADD(day, 3, @Dzis);

    EXEC @Ret = dbo.usp_ZlozZamowienie
        @KlientID = @KlientID,
        @Pozycje = @Pozycje,
        @WymaganyTermin = @Data,
        @ZamowienieID = @ZamPilneID OUTPUT,
        @PlanowanyTermin = @PlanTermin OUTPUT;

    SELECT @IlMag = IloscZMagazynu, @IlProd = IloscDoProdukcji
    FROM dbo.PozycjeZamowienia WHERE ZamowienieID = @ZamPilneID AND ProduktID = @ProdID;
    SELECT @Dost = Dostepne FROM dbo.MagazynProduktow WHERE ProduktID = @ProdID;

    INSERT INTO @Wyniki VALUES (
        7, N'Termin pilny (12 szt. za 3 dni: 5 mag + 7 prod)',
        CASE WHEN @Ret = 0 AND @IlMag = 5 AND @IlProd = 7 AND @Dost = 0 THEN 'PASS' ELSE 'FAIL' END,
        CONCAT(N'ZMag=', @IlMag, N', DoProd=', @IlProd, N', DostepnePo=', @Dost)
    );

    -- TEST 8: Samo sprawdzenie (@TylkoSprawdz = 1 niczego nie zapisuje)
    SELECT @PrzedZam = COUNT(*) FROM dbo.Zamowienia;
    SELECT @PrzedZlec = COUNT(*) FROM dbo.ZleceniaProdukcyjne;
    SELECT @PrzedRez = Zarezerwowane FROM dbo.MagazynProduktow WHERE ProduktID = @ProdID;

    DELETE FROM @Pozycje;
    INSERT INTO @Pozycje VALUES (@ProdID, 3);
    SET @Data = DATEADD(day, 10, @Dzis);

    EXEC @Ret = dbo.usp_ZlozZamowienie
        @KlientID = @KlientID,
        @Pozycje = @Pozycje,
        @WymaganyTermin = @Data,
        @TylkoSprawdz = 1,
        @ZamowienieID = @ZamSprawdzID OUTPUT,
        @PlanowanyTermin = @PlanTermin OUTPUT;

    SELECT @PoZam = COUNT(*) FROM dbo.Zamowienia;
    SELECT @PoZlec = COUNT(*) FROM dbo.ZleceniaProdukcyjne;
    SELECT @PoRez = Zarezerwowane FROM dbo.MagazynProduktow WHERE ProduktID = @ProdID;

    INSERT INTO @Wyniki VALUES (
        8, N'Samo sprawdzenie (@TylkoSprawdz = 1 nic nie zapisuje)',
        CASE WHEN @Ret = 0 AND @ZamSprawdzID IS NULL AND @PrzedZam = @PoZam AND @PrzedZlec = @PoZlec AND @PrzedRez = @PoRez THEN 'PASS' ELSE 'FAIL' END,
        CONCAT(N'Zam:', @PrzedZam, N'->', @PoZam, N', Zlec:', @PrzedZlec, N'->', @PoZlec, N', Rez:', @PrzedRez, N'->', @PoRez)
    );

    -- TEST 9: Pełna ścieżka zamówienia z testu 5 (rabat, wpłata, produkcja, wysyłka)
    -- 25 szt. * 150 zł = 3750 zł; po rabacie 10% = 3375 zł
    EXEC dbo.usp_PrzyznajRabat @ZamowienieID = @ZamZwykleID, @Rabat = 0.100;
    EXEC dbo.usp_RejestrujPlatnosc @ZamowienieID = @ZamZwykleID, @MetodaID = @MetodaPrzelewID, @Kwota = 3375.00, @IdTransakcji = 'TEST-TRX-001';
    EXEC dbo.usp_RozliczPlatnosc @IdTransakcji = 'TEST-TRX-001', @Wynik = 'ZAKSIEGOWANA';

    SELECT @ZlecID = ZlecenieID FROM dbo.ZleceniaProdukcyjne WHERE ZamowienieID = @ZamZwykleID;
    EXEC dbo.usp_RozpocznijZlecenie @ZlecenieID = @ZlecID;
    EXEC dbo.usp_ZakonczZlecenie @ZlecenieID = @ZlecID;
    EXEC dbo.usp_WyslijZamowienie @ZamowienieID = @ZamZwykleID;

    SELECT @StatusZam = Status FROM dbo.Zamowienia WHERE ZamowienieID = @ZamZwykleID;
    SELECT @StatusZlec = Status FROM dbo.ZleceniaProdukcyjne WHERE ZlecenieID = @ZlecID;
    SELECT @StanFiz = StanFizyczny, @Zarez = Zarezerwowane FROM dbo.MagazynProduktow WHERE ProduktID = @ProdID;

    INSERT INTO @Wyniki VALUES (
        9, N'Pełna ścieżka (wpłata, produkcja, wysyłka i stan magazynu)',
        CASE WHEN @StatusZam = 'WYSLANE' AND @StatusZlec = 'ZAKONCZONE' AND @StanFiz = 5 AND @Zarez = 5 THEN 'PASS' ELSE 'FAIL' END,
        CONCAT(N'Zam=', @StatusZam, N', Zlec=', @StatusZlec, N', Stan=', @StanFiz, N', Zarez=', @Zarez)
    );

    -- TEST 10: Anulowanie zamówienia z testu 7 (zwalnia 5 szt. rezerwacji i 7 Rbh mocy)
    SELECT @ZlecID = ZlecenieID FROM dbo.ZleceniaProdukcyjne WHERE ZamowienieID = @ZamPilneID;
    EXEC dbo.usp_AnulujZamowienie @ZamowienieID = @ZamPilneID;

    SELECT @StatusZam = Status FROM dbo.Zamowienia WHERE ZamowienieID = @ZamPilneID;
    SELECT @StatusZlec = Status FROM dbo.ZleceniaProdukcyjne WHERE ZlecenieID = @ZlecID;
    SELECT @IlePlan = COUNT(*) FROM dbo.PlanProdukcji WHERE ZlecenieID = @ZlecID;
    SELECT @Zarez = Zarezerwowane, @Dost = Dostepne FROM dbo.MagazynProduktow WHERE ProduktID = @ProdID;

    INSERT INTO @Wyniki VALUES (
        10, N'Anulowanie zamówienia (zwalnia rezerwacje i moc)',
        CASE WHEN @StatusZam = 'ANULOWANE' AND @StatusZlec = 'ANULOWANE' AND @IlePlan = 0 AND @Zarez = 0 AND @Dost = 5 THEN 'PASS' ELSE 'FAIL' END,
        CONCAT(N'Zam=', @StatusZam, N', Zlec=', @StatusZlec, N', WpisyPlanu=', @IlePlan, N', Dostepne=', @Dost)
    );

    -- TEST 11: Płatność odroczona (2 szt.  produkcja rusza przed zaksięgowaniem wpłaty)
    DELETE FROM @Pozycje;
    INSERT INTO @Pozycje VALUES (@ProdID, 2);
    SET @Data = DATEADD(day, 10, @Dzis);

    EXEC @Ret = dbo.usp_ZlozZamowienie
        @KlientID = @KlientID,
        @Pozycje = @Pozycje,
        @WymaganyTermin = @Data,
        @ZamowienieID = @ZamOdroczoneID OUTPUT,
        @PlanowanyTermin = @PlanTermin OUTPUT;

    EXEC dbo.usp_RejestrujPlatnosc @ZamowienieID = @ZamOdroczoneID, @MetodaID = @MetodaOdroczID, @Kwota = 300.00, @IdTransakcji = 'TEST-TRX-ODROCZ';
    SELECT @ZlecID = ZlecenieID FROM dbo.ZleceniaProdukcyjne WHERE ZamowienieID = @ZamOdroczoneID;
    EXEC dbo.usp_RozpocznijZlecenie @ZlecenieID = @ZlecID;

    SELECT @StatusZam = Status FROM dbo.Zamowienia WHERE ZamowienieID = @ZamOdroczoneID;
    SELECT @StatusZlec = Status FROM dbo.ZleceniaProdukcyjne WHERE ZlecenieID = @ZlecID;

    INSERT INTO @Wyniki VALUES (
        11, N'Płatność odroczona (produkcja rusza bez wpłaty)',
        CASE WHEN @StatusZam = 'W_PRODUKCJI' AND @StatusZlec = 'W_TOKU' THEN 'PASS' ELSE 'FAIL' END,
        CONCAT(N'Zam=', @StatusZam, N', Zlec=', @StatusZlec)
    );

    -- TEST 12: Uzupełnianie magazynu – podgląd (popyt 25+2=27, potrzeba 27-5=22, nic nie zapisuje)
    SELECT @Popyt = Popyt, @Potrzeba = DoProdukcji
    FROM dbo.ufn_PlanUzupelnienia(@Dzis, 1.000) WHERE ProduktID = @ProdID;

    SELECT @PrzedZlec = COUNT(*) FROM dbo.ZleceniaProdukcyjne WHERE ZamowienieID IS NULL;

    EXEC dbo.usp_UzupelnijMagazyn
        @Miesiac = @Dzis,
        @ProcentPopytu = 1.000,
        @MaxProcentMocy = 0.300,
        @Dni = 5,
        @TylkoPodglad = 1;

    SELECT @PoZlec = COUNT(*) FROM dbo.ZleceniaProdukcyjne WHERE ZamowienieID IS NULL;

    INSERT INTO @Wyniki VALUES (
        12, N'Uzupełnianie magazynu – podgląd (popyt 27, potrzeba 22, bez zapisu)',
        CASE WHEN @Popyt = 27 AND @Potrzeba = 22 AND @PrzedZlec = @PoZlec THEN 'PASS' ELSE 'FAIL' END,
        CONCAT(N'Popyt=', @Popyt, N', Potrzeba=', @Potrzeba, N', ZlecNaMag:', @PrzedZlec, N'->', @PoZlec)
    );

    -- TEST 13: Uzupełnianie magazynu – zapis (30% mocy przez 5 dni = 15 Rbh -> 15 szt.)
    EXEC dbo.usp_UzupelnijMagazyn
        @Miesiac = @Dzis,
        @ProcentPopytu = 1.000,
        @MaxProcentMocy = 0.300,
        @Dni = 5,
        @TylkoPodglad = 0;

    SELECT @IloscMag = Ilosc
    FROM dbo.ZleceniaProdukcyjne
    WHERE ProduktID = @ProdID AND ZamowienieID IS NULL;

    INSERT INTO @Wyniki VALUES (
        13, N'Uzupełnianie magazynu – zapis (limit mocy 30% x 5 dni = 15 szt.)',
        CASE WHEN @IloscMag = 15 THEN 'PASS' ELSE 'FAIL' END,
        CONCAT(N'ZaplanowanoNaMagazyn=', ISNULL(CAST(@IloscMag AS nvarchar(20)), N'NULL'))
    );

    -- TEST 14: Odczyt wszystkich 12 widoków raportowych
    SELECT @Cnt = COUNT(*) FROM dbo.vw_KosztProduktu;
    SELECT @Cnt = COUNT(*) FROM dbo.vw_KosztyProdukcji;
    SELECT @Cnt = COUNT(*) FROM dbo.vw_KosztyProdukcjiKategorii;
    SELECT @Cnt = COUNT(*) FROM dbo.vw_WartoscZamowienia;
    SELECT @Cnt = COUNT(*) FROM dbo.vw_HistoriaZamowienKlienta;
    SELECT @Cnt = COUNT(*) FROM dbo.vw_SprzedazKategorii;
    SELECT @Cnt = COUNT(*) FROM dbo.vw_PopytMiesieczny;
    SELECT @Cnt = COUNT(*) FROM dbo.vw_StanMagazynu;
    SELECT @Cnt = COUNT(*) FROM dbo.vw_PlanProdukcji;
    SELECT @Cnt = COUNT(*) FROM dbo.vw_ObciazenieMocy;
    SELECT @Cnt = COUNT(*) FROM dbo.vw_DecyzjeRealizacji;
    SELECT @Cnt = COUNT(*) FROM dbo.vw_PilnoscZamowien;

    INSERT INTO @Wyniki VALUES (14, N'Wszystkie 12 widoków daje się odczytać', 'PASS', N'12/12 widoków OK');

    ROLLBACK TRANSACTION;
END TRY
BEGIN CATCH
    SET @ErrNum = ERROR_NUMBER();
    SET @ErrMsg = ERROR_MESSAGE();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT INTO @Wyniki VALUES (99, N'BŁĄD KRYTYCZNY W CZĘŚCI 1', 'FAIL', CONCAT(N'Kod ', @ErrNum, N': ', @ErrMsg));
END CATCH;



-- TEST 15:  za dużo godzin w dniu
BEGIN TRANSACTION;
BEGIN TRY
    INSERT INTO dbo.Kategorie (Nazwa, Aktywny) VALUES (N'TEST_K15', 1);
    SET @KatID = SCOPE_IDENTITY();
    INSERT INTO dbo.Produkty (KategoriaID, Nazwa, CenaKatalogowa, CzasMontazuRbh) VALUES (@KatID, N'TEST_P15', 100, 1);
    SET @ProdID = SCOPE_IDENTITY();
    SET @Data = DATEADD(day, 5, @Dzis);
    IF EXISTS (SELECT 1 FROM dbo.KalendarzProdukcji WHERE Data = @Data)
        UPDATE dbo.KalendarzProdukcji SET DostepneRbh = 10.00 WHERE Data = @Data;
    ELSE
        INSERT INTO dbo.KalendarzProdukcji (Data, DostepneRbh) VALUES (@Data, 10.00);
    INSERT INTO dbo.ZleceniaProdukcyjne (ProduktID, Ilosc, KosztJednostkowy, RbhNaSztuke) VALUES (@ProdID, 15, 70, 1);
    SET @ZlecID = SCOPE_IDENTITY();

    INSERT INTO dbo.PlanProdukcji (ZlecenieID, Data, PrzydzieloneRbh) VALUES (@ZlecID, @Data, 12.00);

    ROLLBACK TRANSACTION;
    INSERT INTO @Wyniki VALUES (15, N'Trigger: za dużo godzin w dniu (51001)', 'FAIL', N'Operacja przeszła zamiast rzucić błąd.');
END TRY
BEGIN CATCH
    SET @ErrNum = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT INTO @Wyniki VALUES (15, N'Trigger: za dużo godzin w dniu (51001)',
        CASE WHEN @ErrNum = 51001 THEN 'PASS' ELSE 'FAIL' END, CONCAT(N'Kod=', @ErrNum, N' | ', @ErrMsg));
END CATCH;

-- TEST 16: obniżenie mocy poniżej planu
BEGIN TRANSACTION;
BEGIN TRY
    INSERT INTO dbo.Kategorie (Nazwa, Aktywny) VALUES (N'TEST_K16', 1);
    SET @KatID = SCOPE_IDENTITY();
    INSERT INTO dbo.Produkty (KategoriaID, Nazwa, CenaKatalogowa, CzasMontazuRbh) VALUES (@KatID, N'TEST_P16', 100, 1);
    SET @ProdID = SCOPE_IDENTITY();
    SET @Data = DATEADD(day, 6, @Dzis);
    IF EXISTS (SELECT 1 FROM dbo.KalendarzProdukcji WHERE Data = @Data)
        UPDATE dbo.KalendarzProdukcji SET DostepneRbh = 10.00 WHERE Data = @Data;
    ELSE
        INSERT INTO dbo.KalendarzProdukcji (Data, DostepneRbh) VALUES (@Data, 10.00);
    INSERT INTO dbo.ZleceniaProdukcyjne (ProduktID, Ilosc, KosztJednostkowy, RbhNaSztuke) VALUES (@ProdID, 8, 70, 1);
    SET @ZlecID = SCOPE_IDENTITY();
    INSERT INTO dbo.PlanProdukcji (ZlecenieID, Data, PrzydzieloneRbh) VALUES (@ZlecID, @Data, 8.00);

    UPDATE dbo.KalendarzProdukcji SET DostepneRbh = 5.00 WHERE Data = @Data;

    ROLLBACK TRANSACTION;
    INSERT INTO @Wyniki VALUES (16, N'Trigger: obniżenie mocy zajętego dnia (51002)', 'FAIL', N'Operacja przeszła zamiast rzucić błąd.');
END TRY
BEGIN CATCH
    SET @ErrNum = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT INTO @Wyniki VALUES (16, N'Trigger: obniżenie mocy zajętego dnia (51002)',
        CASE WHEN @ErrNum = 51002 THEN 'PASS' ELSE 'FAIL' END, CONCAT(N'Kod=', @ErrNum, N' | ', @ErrMsg));
END CATCH;

-- TEST 17: nieaktywny produkt
BEGIN TRANSACTION;
BEGIN TRY
    IF NOT EXISTS (SELECT 1 FROM dbo.Kraje WHERE KodISO = 'PL') INSERT INTO dbo.Kraje VALUES ('PL', N'Polska');
    INSERT INTO dbo.Klienci (TypKlienta, Imie, Nazwisko, Email) VALUES ('I', N'Jan', N'Test', N't17@example.com');
    SET @KlientID = SCOPE_IDENTITY();
    INSERT INTO dbo.Adresy (KlientID, Ulica, KodPocztowy, Miasto, KodISO, CzyGlowny) VALUES (@KlientID, N'A 1', '00-001', N'W', 'PL', 1);
    SET @AdresID = SCOPE_IDENTITY();
    INSERT INTO dbo.Zamowienia (KlientID, AdresDostawyID) VALUES (@KlientID, @AdresID);
    SET @ZamTmpID = SCOPE_IDENTITY();
    INSERT INTO dbo.Kategorie (Nazwa, Aktywny) VALUES (N'TEST_K17', 1);
    SET @KatID = SCOPE_IDENTITY();
    INSERT INTO dbo.Produkty (KategoriaID, Nazwa, CenaKatalogowa, Aktywny) VALUES (@KatID, N'TEST_P17_Nieakt', 100, 0);
    SET @ProdNieaktID = SCOPE_IDENTITY();

    INSERT INTO dbo.PozycjeZamowienia (ZamowienieID, ProduktID, Ilosc, CenaJednostkowa, IloscZMagazynu, IloscDoProdukcji)
    VALUES (@ZamTmpID, @ProdNieaktID, 1, 100, 0, 1);

    ROLLBACK TRANSACTION;
    INSERT INTO @Wyniki VALUES (17, N'Trigger: nieaktywny produkt (51003)', 'FAIL', N'Operacja przeszła zamiast rzucić błąd.');
END TRY
BEGIN CATCH
    SET @ErrNum = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT INTO @Wyniki VALUES (17, N'Trigger: nieaktywny produkt (51003)',
        CASE WHEN @ErrNum = 51003 THEN 'PASS' ELSE 'FAIL' END, CONCAT(N'Kod=', @ErrNum, N' | ', @ErrMsg));
END CATCH;

-- TEST 18: nieaktywna kategoria
BEGIN TRANSACTION;
BEGIN TRY
    IF NOT EXISTS (SELECT 1 FROM dbo.Kraje WHERE KodISO = 'PL') INSERT INTO dbo.Kraje VALUES ('PL', N'Polska');
    INSERT INTO dbo.Klienci (TypKlienta, Imie, Nazwisko, Email) VALUES ('I', N'Jan', N'Test', N't18@example.com');
    SET @KlientID = SCOPE_IDENTITY();
    INSERT INTO dbo.Adresy (KlientID, Ulica, KodPocztowy, Miasto, KodISO, CzyGlowny) VALUES (@KlientID, N'A 1', '00-001', N'W', 'PL', 1);
    SET @AdresID = SCOPE_IDENTITY();
    INSERT INTO dbo.Zamowienia (KlientID, AdresDostawyID) VALUES (@KlientID, @AdresID);
    SET @ZamTmpID = SCOPE_IDENTITY();
    INSERT INTO dbo.Kategorie (Nazwa, Aktywny) VALUES (N'TEST_K18_Nieakt', 0);
    SET @KatNieaktID = SCOPE_IDENTITY();
    INSERT INTO dbo.Produkty (KategoriaID, Nazwa, CenaKatalogowa, Aktywny) VALUES (@KatNieaktID, N'TEST_P18', 100, 1);
    SET @ProdZNieaktID = SCOPE_IDENTITY();

    INSERT INTO dbo.PozycjeZamowienia (ZamowienieID, ProduktID, Ilosc, CenaJednostkowa, IloscZMagazynu, IloscDoProdukcji)
    VALUES (@ZamTmpID, @ProdZNieaktID, 1, 100, 0, 1);

    ROLLBACK TRANSACTION;
    INSERT INTO @Wyniki VALUES (18, N'Trigger: nieaktywna kategoria (51003)', 'FAIL', N'Operacja przeszła zamiast rzucić błąd.');
END TRY
BEGIN CATCH
    SET @ErrNum = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT INTO @Wyniki VALUES (18, N'Trigger: nieaktywna kategoria (51003)',
        CASE WHEN @ErrNum = 51003 THEN 'PASS' ELSE 'FAIL' END, CONCAT(N'Kod=', @ErrNum, N' | ', @ErrMsg));
END CATCH;

-- TEST 19:  za duży rabat (> Ustawienia.MaxRabat)
BEGIN TRANSACTION;
BEGIN TRY
    IF EXISTS (SELECT 1 FROM dbo.Ustawienia WHERE UstawienieID = 1)
        UPDATE dbo.Ustawienia SET MaxRabat = 0.300 WHERE UstawienieID = 1;
    ELSE
        INSERT INTO dbo.Ustawienia (UstawienieID, StawkaRbh, MaxRabat, DniDalekiTermin) VALUES (1, 50.00, 0.300, 30);
    IF NOT EXISTS (SELECT 1 FROM dbo.Kraje WHERE KodISO = 'PL') INSERT INTO dbo.Kraje VALUES ('PL', N'Polska');
    INSERT INTO dbo.Klienci (TypKlienta, Imie, Nazwisko, Email) VALUES ('I', N'Jan', N'Test', N't19@example.com');
    SET @KlientID = SCOPE_IDENTITY();
    INSERT INTO dbo.Adresy (KlientID, Ulica, KodPocztowy, Miasto, KodISO, CzyGlowny) VALUES (@KlientID, N'A 1', '00-001', N'W', 'PL', 1);
    SET @AdresID = SCOPE_IDENTITY();
    INSERT INTO dbo.Zamowienia (KlientID, AdresDostawyID) VALUES (@KlientID, @AdresID);
    SET @ZamTmpID = SCOPE_IDENTITY();

    UPDATE dbo.Zamowienia SET Rabat = 0.400 WHERE ZamowienieID = @ZamTmpID;

    ROLLBACK TRANSACTION;
    INSERT INTO @Wyniki VALUES (19, N'Trigger: za duży rabat (51004)', 'FAIL', N'Operacja przeszła zamiast rzucić błąd.');
END TRY
BEGIN CATCH
    SET @ErrNum = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT INTO @Wyniki VALUES (19, N'Trigger: za duży rabat (51004)',
        CASE WHEN @ErrNum = 51004 THEN 'PASS' ELSE 'FAIL' END, CONCAT(N'Kod=', @ErrNum, N' | ', @ErrMsg));
END CATCH;

-- TEST 20: niedozwolony skok statusu zamówienia
BEGIN TRANSACTION;
BEGIN TRY
    IF NOT EXISTS (SELECT 1 FROM dbo.Kraje WHERE KodISO = 'PL') INSERT INTO dbo.Kraje VALUES ('PL', N'Polska');
    INSERT INTO dbo.Klienci (TypKlienta, Imie, Nazwisko, Email) VALUES ('I', N'Jan', N'Test', N't20@example.com');
    SET @KlientID = SCOPE_IDENTITY();
    INSERT INTO dbo.Adresy (KlientID, Ulica, KodPocztowy, Miasto, KodISO, CzyGlowny) VALUES (@KlientID, N'A 1', '00-001', N'W', 'PL', 1);
    SET @AdresID = SCOPE_IDENTITY();
    INSERT INTO dbo.Zamowienia (KlientID, AdresDostawyID) VALUES (@KlientID, @AdresID);
    SET @ZamTmpID = SCOPE_IDENTITY();

    UPDATE dbo.Zamowienia SET Status = 'WYSLANE', DataWysylki = @Dzis WHERE ZamowienieID = @ZamTmpID;

    ROLLBACK TRANSACTION;
    INSERT INTO @Wyniki VALUES (20, N'Trigger: niedozwolony status zamówienia (51005)', 'FAIL', N'Operacja przeszła zamiast rzucić błąd.');
END TRY
BEGIN CATCH
    SET @ErrNum = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT INTO @Wyniki VALUES (20, N'Trigger: niedozwolony status zamówienia (51005)',
        CASE WHEN @ErrNum = 51005 THEN 'PASS' ELSE 'FAIL' END, CONCAT(N'Kod=', @ErrNum, N' | ', @ErrMsg));
END CATCH;

-- TEST 21: realizacja bez wpłaty i bez płatności odroczonej
BEGIN TRANSACTION;
BEGIN TRY
    IF NOT EXISTS (SELECT 1 FROM dbo.Kraje WHERE KodISO = 'PL') INSERT INTO dbo.Kraje VALUES ('PL', N'Polska');
    INSERT INTO dbo.Klienci (TypKlienta, Imie, Nazwisko, Email) VALUES ('I', N'Jan', N'Test', N't21@example.com');
    SET @KlientID = SCOPE_IDENTITY();
    INSERT INTO dbo.Adresy (KlientID, Ulica, KodPocztowy, Miasto, KodISO, CzyGlowny) VALUES (@KlientID, N'A 1', '00-001', N'W', 'PL', 1);
    SET @AdresID = SCOPE_IDENTITY();
    INSERT INTO dbo.Zamowienia (KlientID, AdresDostawyID) VALUES (@KlientID, @AdresID);
    SET @ZamTmpID = SCOPE_IDENTITY();

    UPDATE dbo.Zamowienia SET Status = 'W_PRODUKCJI' WHERE ZamowienieID = @ZamTmpID;

    ROLLBACK TRANSACTION;
    INSERT INTO @Wyniki VALUES (21, N'Trigger: realizacja bez wpłaty (51006)', 'FAIL', N'Operacja przeszła zamiast rzucić błąd.');
END TRY
BEGIN CATCH
    SET @ErrNum = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT INTO @Wyniki VALUES (21, N'Trigger: realizacja bez wpłaty (51006)',
        CASE WHEN @ErrNum = 51006 THEN 'PASS' ELSE 'FAIL' END, CONCAT(N'Kod=', @ErrNum, N' | ', @ErrMsg));
END CATCH;

-- TEST 22:  niedozwolony status zlecenia
BEGIN TRANSACTION;
BEGIN TRY
    INSERT INTO dbo.Kategorie (Nazwa, Aktywny) VALUES (N'TEST_K22', 1);
    SET @KatID = SCOPE_IDENTITY();
    INSERT INTO dbo.Produkty (KategoriaID, Nazwa, CenaKatalogowa, CzasMontazuRbh) VALUES (@KatID, N'TEST_P22', 100, 1);
    SET @ProdID = SCOPE_IDENTITY();
    INSERT INTO dbo.ZleceniaProdukcyjne (ProduktID, Ilosc, KosztJednostkowy, RbhNaSztuke) VALUES (@ProdID, 5, 70, 1);
    SET @ZlecID = SCOPE_IDENTITY();

    UPDATE dbo.ZleceniaProdukcyjne SET Status = 'ZAKONCZONE', DataZakonczenia = @Dzis WHERE ZlecenieID = @ZlecID;

    ROLLBACK TRANSACTION;
    INSERT INTO @Wyniki VALUES (22, N'Trigger: niedozwolony status zlecenia (51007)', 'FAIL', N'Operacja przeszła zamiast rzucić błąd.');
END TRY
BEGIN CATCH
    SET @ErrNum = ERROR_NUMBER(); SET @ErrMsg = ERROR_MESSAGE();
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT INTO @Wyniki VALUES (22, N'Trigger: niedozwolony status zlecenia (51007)',
        CASE WHEN @ErrNum = 51007 THEN 'PASS' ELSE 'FAIL' END, CONCAT(N'Kod=', @ErrNum, N' | ', @ErrMsg));
END CATCH;


IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

SELECT Nr, Test, Status, Szczegoly
FROM @Wyniki
ORDER BY Nr;

DECLARE @Zdane int = (SELECT COUNT(*) FROM @Wyniki WHERE Status = 'PASS');
DECLARE @Wszystkie int = (SELECT COUNT(*) FROM @Wyniki);
PRINT CONCAT(N'=== PODSUMOWANIE TESTÓW: ', @Zdane, N' / ', @Wszystkie, N' PASS ===');