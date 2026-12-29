
"""
simulate.py — Symulator ruchu w firmie produkcyjnej + testy weryfikacyjne.

Wymagania:
    pip install pyodbc faker python-dotenv
"""

from __future__ import annotations

import argparse
import logging
import os
import random
import uuid
from collections import Counter
from contextlib import closing, contextmanager
from dataclasses import dataclass, field
from datetime import date, timedelta
from decimal import Decimal
from typing import Optional

import pyodbc
from dotenv import load_dotenv
from faker import Faker

load_dotenv()

MSSQL_DRIVER = os.getenv("MSSQL_DRIVER", "ODBC Driver 18 for SQL Server")
MSSQL_SERVER = os.getenv("MSSQL_SERVER", r"localhost\SQLEXPRESS")
MSSQL_DATABASE = os.getenv("MSSQL_DATABASE", "FurnitureSourceDB")
MSSQL_TRUSTED = os.getenv("MSSQL_TRUSTED_CONNECTION", "yes")
MSSQL_USER = os.getenv("MSSQL_USER")
MSSQL_PASSWORD = os.getenv("MSSQL_PASSWORD")

if MSSQL_TRUSTED.lower() in ("yes", "true", "1") or not MSSQL_USER:
    CONN_STR = (
        f"DRIVER={{{MSSQL_DRIVER}}};"
        f"SERVER={MSSQL_SERVER};"
        f"DATABASE={MSSQL_DATABASE};"
        "Trusted_Connection=yes;"
        "TrustServerCertificate=yes;"
    )
else:
    CONN_STR = (
        f"DRIVER={{{MSSQL_DRIVER}}};"
        f"SERVER={MSSQL_SERVER};"
        f"DATABASE={MSSQL_DATABASE};"
        f"UID={MSSQL_USER};"
        f"PWD={MSSQL_PASSWORD};"
        "TrustServerCertificate=yes;"
    )

END_DATE = date.today()
# symulacja 6 miesiecy wstecz
START_DATE = END_DATE - timedelta(days=180)  

INITIAL_INDIVIDUALS = 30        # poczatkowa liczba klientow indywidualnych
INITIAL_COMPANIES = 15          # poczatkowa ilosc klientow firmowych

DEFAULT_DAILY_RBH = Decimal("48.00")        # Domyślna dzienna liczba RBH 


''' ==== Prawdopodobieństwa zdarzeń ==== '''

PROB_NEW_CLIENTS_DAILY = 0.30       # Prawdopodobienstwo nowego klienta
PROB_PAYMENT_REJECTED = 0.10        # Prawdopodobienstwo odrzucenia platnosci
PROB_PRODUCTION_DELAY = 0.10        # Prawdopodobienstwo opoznienia

# Dzienna szansa anulowania dla każdego otwartego zamówienia (okolo 0.45% dziennie)
PROB_DAILY_CANCEL_OPEN_ORDER = 0.0045

RANDOM_SEED: Optional[int] = 42  # 42 dla stalych symulacji | None dla zmiennych symulacji

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    datefmt="%H:%M:%S",
)
log = logging.getLogger("simulate")


# =============================================================================
# STRUKTURY POMOCNICZE I STATYSTYKI
# =============================================================================



@dataclass
class SimStats:         # Podsumowanie symulacji
    clients_added: int = 0
    addresses_added: int = 0
    orders_attempted: int = 0
    orders_accepted: int = 0
    orders_rejected_deadline: int = 0
    orders_rejected_capacity: int = 0
    discounts_granted: int = 0
    payments_registered: int = 0
    payments_settled_ok: int = 0
    payments_rejected: int = 0
    jobs_started: int = 0
    jobs_delayed: int = 0
    jobs_finished: int = 0
    orders_shipped: int = 0
    orders_cancelled: int = 0
    replenishments_run: int = 0
    quarterly_price_updates: int = 0
    errors: Counter = field(default_factory=Counter)


def fetch_last_resultset(cursor: pyodbc.Cursor) -> list[tuple]:     # Dane zwrocone przez ostatni SELECT
    last_rows: list[tuple] = []
    while True:
        if cursor.description is not None:
            last_rows = cursor.fetchall()
        if not cursor.nextset():
            break
    return last_rows


def drain_cursor(cursor: pyodbc.Cursor) -> None:            # Zabezpieczenie procedur przed bledem ODBC
    while cursor.nextset():
        pass


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser()
    parser.add_argument("--mode", choices=["backfill", "daily"], default="backfill")
    parser.add_argument("--days", type=int, default=180)
    parser.add_argument("--date", type=date.fromisoformat, default=None)
    return parser.parse_args()


# =============================================================================
# GENERATOR DANYCH (FAKER) ZGODNY Z CONSTRAINTS BAZY
# =============================================================================


class DataFactory:
    def __init__(self, conn: pyodbc.Connection, seed: Optional[int] = None) -> None:
        self.fake = Faker("pl_PL")
        if seed is not None:
            Faker.seed(seed)
            random.seed(seed)

        self.used_emails: set[str] = set()
        self.used_nips: set[str] = set()
        self.country_codes: list[str] = []

        cur = conn.cursor()
        cur.execute("SELECT Email FROM dbo.Klienci")
        self.used_emails.update(row[0].lower() for row in cur.fetchall())

        cur.execute("SELECT NIP FROM dbo.Klienci WHERE NIP IS NOT NULL")
        self.used_nips.update(row[0].strip() for row in cur.fetchall())

        cur.execute("SELECT KodISO FROM dbo.Kraje")
        self.country_codes = [row[0].strip() for row in cur.fetchall()]
        if not self.country_codes:
            raise RuntimeError("Tabela dbo.Kraje jest pusta — uzupełnij słownik krajów przed symulacją ")

    def unique_email(self, label: str) -> str:
        clean = "".join(ch for ch in label.lower() if ch.isalnum())[:20] or "klient"
        domains = ["example.pl", "firma.pl", "poczta.test", "mail.pl"]
        while True:
            suffix = uuid.uuid4().hex[:6]
            email = f"{clean}.{suffix}@{random.choice(domains)}"[:150]
            if email.lower() not in self.used_emails:
                self.used_emails.add(email.lower())
                return email

    def unique_nip(self) -> str:        # NIP zgodny z CK_Klienci_NIP i UX_Klienci_NIP
        while True:
            nip = "".join(str(random.randint(0, 9)) for _ in range(10))
            if nip[0] != "0" and nip not in self.used_nips:
                self.used_nips.add(nip)
                return nip

    def phone(self) -> str:
        return f"+48 {random.randint(500, 899)} {random.randint(100, 999)} {random.randint(100, 999)}"

    def country_iso(self) -> str:
        if "PL" in self.country_codes and random.random() < 0.85:
            return "PL"
        return random.choice(self.country_codes)

    def make_client(self, typ: str) -> dict:
        if typ == "I":
            imie = self.fake.first_name()[:50]
            nazwisko = self.fake.last_name()[:80]
            return {
                "TypKlienta": "I",
                "Imie": imie,
                "Nazwisko": nazwisko,
                "NazwaFirmy": None,
                "NIP": None,
                "Email": self.unique_email(f"{imie}{nazwisko}"),
                "Telefon": self.phone(),
            }
        else:
            nazwa = self.fake.company()[:150]
            return {
                "TypKlienta": "F",
                "Imie": None,
                "Nazwisko": None,
                "NazwaFirmy": nazwa,
                "NIP": self.unique_nip(),
                "Email": self.unique_email(nazwa),
                "Telefon": self.phone(),
            }

    def make_address(self) -> dict:
        return {
            "Ulica": self.fake.street_address()[:100],
            "KodPocztowy": self.fake.postcode()[:10],
            "Miasto": self.fake.city()[:60],
            "KodISO": self.country_iso(),
        }


# =============================================================================
# OPERACJE NA BAZIE (WYWOŁANIA PROCEDUR)
# =============================================================================

def ensure_prerequisites_and_calendar(conn: pyodbc.Connection, start_date: date, end_date: date) -> tuple[Decimal, list[tuple[int, bool]]]:
    cur = conn.cursor()

    cur.execute("SELECT TOP 1 MaxRabat FROM dbo.Ustawienia")
    row = cur.fetchone()
    if not row:
        raise RuntimeError("Tabela dbo.Ustawienia jest pusta.")
    max_rabat = Decimal(str(row[0]))

    cur.execute("""
        SELECT COUNT(*)
        FROM dbo.Produkty p
        JOIN dbo.Kategorie k ON k.KategoriaID = p.KategoriaID
        WHERE p.Aktywny = 1 AND k.Aktywny = 1
    """)
    if cur.fetchone()[0] == 0:
        raise RuntimeError("Brak aktywnych produktów w aktywnych kategoriach.")

    cur.execute("SELECT MetodaID, CzyOdroczona FROM dbo.MetodyPlatnosci")
    payment_methods = [(r[0], bool(r[1])) for r in cur.fetchall()]
    if not payment_methods:
        raise RuntimeError("Tabela dbo.MetodyPlatnosci jest pusta.")

    # Kalendarz musi wybiegać min. 90-120 dni poza END_DATE ze względu na odległe terminy (40-60 dni)
    cal_end = end_date + timedelta(days=120)
    log.info("Uzupełnianie KalendarzProdukcji (%s .. %s)...", start_date, cal_end)
    cur.execute(
        "EXEC dbo.usp_UzupelnijKalendarz @Od = ?, @Do = ?, @RbhDziennie = ?",
        start_date,
        cal_end,
        DEFAULT_DAILY_RBH,
    )
    drain_cursor(cur)
    return max_rabat, payment_methods


def add_client_with_addresses(conn: pyodbc.Connection,factory: DataFactory,typ: str,sim_date: date,stats: SimStats,) -> int:
    cur = conn.cursor()
    c = factory.make_client(typ)

    cur.execute(
        """
        SET NOCOUNT ON;
        DECLARE @NewKlientID int;
        EXEC dbo.usp_DodajKlienta
            @TypKlienta = ?,
            @Email = ?,
            @Imie = ?,
            @Nazwisko = ?,
            @NazwaFirmy = ?,
            @NIP = ?,
            @Telefon = ?,
            @KlientID = @NewKlientID OUTPUT,
            @DataSymulacji = ?;
        SELECT @NewKlientID;
        """,
        c["TypKlienta"],
        c["Email"],
        c["Imie"],
        c["Nazwisko"],
        c["NazwaFirmy"],
        c["NIP"],
        c["Telefon"],
        sim_date,
    )
    rows = fetch_last_resultset(cur)
    klient_id = int(rows[0][0])
    stats.clients_added += 1

    num_addresses = random.randint(1, 2)
    for idx in range(num_addresses):
        addr = factory.make_address()
        cur.execute(
            """
            SET NOCOUNT ON;
            DECLARE @NewAdresID int;
            EXEC dbo.usp_DodajAdres
                @KlientID = ?,
                @Ulica = ?,
                @KodPocztowy = ?,
                @Miasto = ?,
                @KodISO = ?,
                @CzyGlowny = ?,
                @AdresID = @NewAdresID OUTPUT;
            SELECT @NewAdresID;
            """,
            klient_id,
            addr["Ulica"],
            addr["KodPocztowy"],
            addr["Miasto"],
            addr["KodISO"],
            1 if idx == 0 else 0,
        )
        fetch_last_resultset(cur)
        stats.addresses_added += 1

    return klient_id


def draw_daily_order_count(dzien: date) -> int:     # Losuje liczbe zamowien w zaleznosci od sezonowosci i dnia tygodnia
    is_weekend = dzien.weekday() >= 5
    is_peak = dzien.month in (8, 9)

    if is_weekend:
        if is_peak:
            return random.choices([0, 1, 2, 3], weights=[30, 40, 20, 10])[0]
        return random.choices([0, 1, 2], weights=[55, 35, 10])[0]

    if is_peak:
        return random.choices([2, 3, 4, 5], weights=[15, 25, 35, 25])[0]

    return random.choices([0, 1, 2, 3, 4], weights=[10, 25, 35, 20, 10])[0]


def draw_deadline(dzien: date) -> Optional[date]:       # Losuje jeden z 4 typów terminu: brak, normalny (7-20), pilny (3-5), odległy (40-60)

    kind = random.choices(["brak", "normalny", "pilny", "odlegly"],weights=[25, 40, 15, 20],)[0]
    if kind == "brak":
        return None
    if kind == "normalny":
        return dzien + timedelta(days=random.randint(7, 20))
    if kind == "pilny":
        return dzien + timedelta(days=random.randint(3, 5))
    return dzien + timedelta(days=random.randint(40, 60))


def place_order(conn: pyodbc.Connection,klient_id: int,typ_klienta: str,adres_id: int,active_product_ids: list[int],dzien: date,stats: SimStats,) -> Optional[int]:
    stats.orders_attempted += 1

    num_items = random.randint(1, min(4, len(active_product_ids)))
    chosen_products = random.sample(active_product_ids, num_items)

    # Firmy zazwyczaj zamawiają większe partie
    values_sql = ", ".join(
        f"({pid}, {random.randint(2, 8) if typ_klienta == 'F' else random.randint(1, 4)})"
        for pid in chosen_products
    )

    wymagany_termin = draw_deadline(dzien)
    koszt_wysylki = Decimal(str(random.choice(["0.00", "19.99", "29.99", "49.00", "79.00"])))

    tsql = f"""
        SET NOCOUNT ON;
        DECLARE @p dbo.TypPozycje;
        INSERT INTO @p (ProduktID, Ilosc) VALUES {values_sql};
        DECLARE @ZamID int, @PlanTermin date, @Ret int;
        EXEC @Ret = dbo.usp_ZlozZamowienie
            @KlientID = ?,
            @Pozycje = @p,
            @AdresID = ?,
            @WymaganyTermin = ?,
            @KosztWysylki = ?,
            @TylkoSprawdz = 0,
            @ZamowienieID = @ZamID OUTPUT,
            @PlanowanyTermin = @PlanTermin OUTPUT,
            @DataSymulacji = ?;
        SELECT @Ret AS RetCode, @ZamID AS ZamowienieID, @PlanTermin AS PlanowanyTermin;
    """

    cur = conn.cursor()
    try:
        cur.execute(tsql, klient_id, adres_id, wymagany_termin, koszt_wysylki, dzien)
        rows = fetch_last_resultset(cur)
    except pyodbc.Error as exc:
        if not conn.autocommit:
            raise
        stats.orders_rejected_capacity += 1
        stats.errors[f"ZlozZamowienie: {str(exc)[:80]}"] += 1
        return None

    if not rows:
        return None

    ret_code, zam_id, _ = rows[0]
    if ret_code == 0 and zam_id is not None:
        stats.orders_accepted += 1
        return int(zam_id)

    stats.orders_rejected_deadline += 1
    return None


def step_discounts_and_payments(conn: pyodbc.Connection,newly_created_orders: list[tuple[int, str]],max_rabat: Decimal,payment_methods: list[tuple[int, bool]],deferred_due_dates: dict[str, date],dzien: date,stats: SimStats,) -> None:
    cur = conn.cursor()
    for zam_id, typ_klienta in newly_created_orders:
        should_discount = (typ_klienta == "F" and random.random() < 0.65) or (
            typ_klienta == "I" and random.random() < 0.15
        )
        if not should_discount or max_rabat <= Decimal("0.05"):
            continue

        upper = min(float(max_rabat), 0.15 if typ_klienta == "F" else 0.10)
        rabat = Decimal(str(round(random.uniform(0.05, upper), 3)))
        try:
            cur.execute("EXEC dbo.usp_PrzyznajRabat @ZamowienieID = ?, @Rabat = ?", zam_id, rabat)
            drain_cursor(cur)
            stats.discounts_granted += 1
        except pyodbc.Error as exc:
            if not conn.autocommit:
                raise
            stats.errors[f"PrzyznajRabat: {str(exc)[:80]}"] += 1

    standard_methods = [m_id for m_id, deferred in payment_methods if not deferred]
    deferred_methods = [m_id for m_id, deferred in payment_methods if deferred]
    all_method_ids = [m_id for m_id, _ in payment_methods]

    cur.execute(
        """
        SELECT z.ZamowienieID, k.TypKlienta, w.Pozostalo
        FROM dbo.Zamowienia z
        JOIN dbo.Klienci k ON k.KlientID = z.KlientID
        JOIN dbo.vw_WartoscZamowienia w ON w.ZamowienieID = z.ZamowienieID
        WHERE z.Status <> 'ANULOWANE'
          AND w.Pozostalo > 0
          AND NOT EXISTS (
              SELECT 1
              FROM dbo.Platnosci p
              WHERE p.ZamowienieID = z.ZamowienieID
                AND p.Status = 'OCZEKUJACA'
          )
        ORDER BY z.ZamowienieID
        """
    )
    unpaid_orders = cur.fetchall()

    for zam_id, typ_klienta, pozostalo in unpaid_orders:
        use_deferred = (
            typ_klienta == "F"
            and bool(deferred_methods)
            and random.random() < 0.40
        )
        if use_deferred:
            metoda_id = random.choice(deferred_methods)
        elif standard_methods:
            metoda_id = random.choice(standard_methods)
        else:
            metoda_id = random.choice(all_method_ids)

        tx_id = str(uuid.uuid4())
        try:
            cur.execute(
                """
                EXEC dbo.usp_RejestrujPlatnosc
                    @ZamowienieID = ?,
                    @MetodaID = ?,
                    @Kwota = ?,
                    @IdTransakcji = ?,
                    @DataSymulacji = ?
                """,
                zam_id,
                metoda_id,
                pozostalo,
                tx_id,
                dzien,
            )
            drain_cursor(cur)
            stats.payments_registered += 1
        except pyodbc.Error as exc:
            if not conn.autocommit:
                raise
            stats.errors[f"RejestrujPlatnosc: {str(exc)[:80]}"] += 1
            continue

        if use_deferred:
            deferred_due_dates[tx_id] = dzien + timedelta(days=random.randint(7, 14))
        else:
            wynik = "ODRZUCONA" if random.random() < PROB_PAYMENT_REJECTED else "ZAKSIEGOWANA"
            try:
                cur.execute(
                    """
                    EXEC dbo.usp_RozliczPlatnosc
                        @IdTransakcji = ?,
                        @Wynik = ?,
                        @DataSymulacji = ?
                    """,
                    tx_id,
                    wynik,
                    dzien,
                )
                drain_cursor(cur)
                if wynik == "ZAKSIEGOWANA":
                    stats.payments_settled_ok += 1
                else:
                    stats.payments_rejected += 1
            except pyodbc.Error as exc:
                if not conn.autocommit:
                    raise
                stats.errors[f"RozliczPlatnosc: {str(exc)[:80]}"] += 1

    due_txs = [tx for tx, due in deferred_due_dates.items() if due <= dzien]
    cur.execute(
        """
        SELECT p.IdTransakcji
        FROM dbo.Platnosci p
        JOIN dbo.MetodyPlatnosci m ON m.MetodaID = p.MetodaID
        WHERE p.Status = 'OCZEKUJACA'
          AND m.CzyOdroczona = 1
          AND DATEDIFF(day, CAST(p.DataUtworzenia AS date), ?) >= 10
        """,
        dzien,
    )
    for (tx_id,) in cur.fetchall():
        if tx_id not in deferred_due_dates and tx_id not in due_txs:
            due_txs.append(tx_id)

    if due_txs:
        cur.execute("SELECT IdTransakcji FROM dbo.Platnosci WHERE Status = 'OCZEKUJACA'")
        still_pending = {r[0] for r in cur.fetchall()}

        for tx_id in due_txs:
            deferred_due_dates.pop(tx_id, None)
            if tx_id not in still_pending:
                continue  # np. zamówienie zostało anulowane przed rozliczeniem

            wynik = "ODRZUCONA" if random.random() < PROB_PAYMENT_REJECTED else "ZAKSIEGOWANA"
            try:
                cur.execute(
                    """
                    EXEC dbo.usp_RozliczPlatnosc
                        @IdTransakcji = ?,
                        @Wynik = ?,
                        @DataSymulacji = ?
                    """,
                    tx_id,
                    wynik,
                    dzien,
                )
                drain_cursor(cur)
                if wynik == "ZAKSIEGOWANA":
                    stats.payments_settled_ok += 1
                else:
                    stats.payments_rejected += 1
            except pyodbc.Error as exc:
                if not conn.autocommit:
                    raise
                stats.errors[f"RozliczPlatnosc(odroczona): {str(exc)[:80]}"] += 1


def step_production_and_shipping(conn: pyodbc.Connection,delayed_jobs: dict[int, date], dzien: date,stats: SimStats,) -> None:
    cur = conn.cursor()

    cur.execute(
        """
        SELECT zp.ZlecenieID
        FROM dbo.ZleceniaProdukcyjne zp
        LEFT JOIN dbo.Zamowienia z ON z.ZamowienieID = zp.ZamowienieID
        WHERE zp.Status = 'ZAPLANOWANE'
          AND zp.PlanowanyStart <= ?
          AND (
              zp.ZamowienieID IS NULL
              OR z.Status IN ('OPLACONE', 'W_PRODUKCJI')
              OR EXISTS (
                  SELECT 1
                  FROM dbo.Platnosci p
                  JOIN dbo.MetodyPlatnosci m ON m.MetodaID = p.MetodaID
                  WHERE p.ZamowienieID = zp.ZamowienieID
                    AND m.CzyOdroczona = 1
                    AND p.Status IN ('OCZEKUJACA', 'ZAKSIEGOWANA')
              )
          )
        ORDER BY zp.PlanowanyStart, zp.ZlecenieID
        """,
        dzien,
    )
    for (zlecenie_id,) in cur.fetchall():
        try:
            cur.execute("EXEC dbo.usp_RozpocznijZlecenie @ZlecenieID = ?", zlecenie_id)
            drain_cursor(cur)
            stats.jobs_started += 1
        except pyodbc.Error as exc:
            if not conn.autocommit:
                raise
            stats.errors[f"RozpocznijZlecenie: {str(exc)[:80]}"] += 1

    cur.execute(
        """
        SELECT ZlecenieID
        FROM dbo.ZleceniaProdukcyjne
        WHERE Status = 'W_TOKU'
          AND PlanowanyKoniec <= ?
        ORDER BY PlanowanyKoniec, ZlecenieID
        """,
        dzien,
    )
    for (zlecenie_id,) in cur.fetchall():
        if zlecenie_id not in delayed_jobs:
            if random.random() < PROB_PRODUCTION_DELAY:
                delayed_jobs[zlecenie_id] = dzien + timedelta(days=random.randint(1, 2))
                stats.jobs_delayed += 1
                continue
        else:
            if dzien < delayed_jobs[zlecenie_id]:
                continue
            delayed_jobs.pop(zlecenie_id, None)

        try:
            cur.execute(
                "EXEC dbo.usp_ZakonczZlecenie @ZlecenieID = ?, @DataSymulacji = ?",
                zlecenie_id,
                dzien,
            )
            drain_cursor(cur)
            stats.jobs_finished += 1
        except pyodbc.Error as exc:
            if not conn.autocommit:
                raise
            stats.errors[f"ZakonczZlecenie: {str(exc)[:80]}"] += 1

    cur.execute(
        """
        SELECT z.ZamowienieID
        FROM dbo.Zamowienia z
        WHERE z.Status = 'GOTOWE_DO_WYSYLKI'
          AND CAST(z.DataZlozenia AS date) < ?
          AND NOT EXISTS (
              SELECT 1
              FROM dbo.ZleceniaProdukcyjne zp
              WHERE zp.ZamowienieID = z.ZamowienieID
                AND zp.DataZakonczenia >= ?
          )
        ORDER BY z.ZamowienieID
        """,
        dzien,
        dzien,
    )
    for (zam_id,) in cur.fetchall():
        try:
            cur.execute(
                "EXEC dbo.usp_WyslijZamowienie @ZamowienieID = ?, @DataSymulacji = ?",
                zam_id,
                dzien,
            )
            drain_cursor(cur)
            stats.orders_shipped += 1
        except pyodbc.Error as exc:
            if not conn.autocommit:
                raise
            stats.errors[f"WyslijZamowienie: {str(exc)[:80]}"] += 1

    cur.execute(
        """
        SELECT ZamowienieID
        FROM dbo.Zamowienia
        WHERE Status NOT IN ('WYSLANE', 'ANULOWANE')
        ORDER BY ZamowienieID
        """
    )
    for (zam_id,) in cur.fetchall():
        if random.random() < PROB_DAILY_CANCEL_OPEN_ORDER:
            try:
                cur.execute("EXEC dbo.usp_AnulujZamowienie @ZamowienieID = ?", zam_id)
                drain_cursor(cur)
                stats.orders_cancelled += 1
            except pyodbc.Error as exc:
                if not conn.autocommit:
                    raise
                stats.errors[f"AnulujZamowienie: {str(exc)[:80]}"] += 1


def step_periodic_events(conn: pyodbc.Connection, dzien: date, stats: SimStats) -> None:        # Zdarzenia okresowe: 1. dnia miesiąca uzupełnianie magazynu, raz na kwartał zmiana cen
    if dzien.day != 1:
        return
    cur = conn.cursor()
    try:
        cur.execute(
            """
            EXEC dbo.usp_UzupelnijMagazyn
                @Miesiac = NULL,
                @ProcentPopytu = 0.500,
                @MaxProcentMocy = 0.300,
                @Dni = 30,
                @TylkoPodglad = 0,
                @DataSymulacji = ?
            """,
            dzien,
        )
        drain_cursor(cur)
        stats.replenishments_run += 1
        log.info("[%s] Uruchomiono usp_UzupelnijMagazyn.", dzien)
    except pyodbc.Error as exc:
        if not conn.autocommit:
            raise
        stats.errors[f"UzupelnijMagazyn: {str(exc)[:80]}"] += 1

    if dzien.month in (1, 4, 7, 10):
        cur.execute("SELECT CzescID, Nazwa FROM dbo.Czesci")
        all_parts = cur.fetchall()
        steel_parts = [r[0] for r in all_parts if "stal" in r[1].lower()]
        other_parts = [r[0] for r in all_parts if r[0] not in steel_parts]

        if steel_parts:
            placeholders = ",".join("?" for _ in steel_parts)
            cur.execute(
                f"UPDATE dbo.Czesci SET KosztJednostkowy = ROUND(KosztJednostkowy * 1.10, 2) "
                f"WHERE CzescID IN ({placeholders})",
                *steel_parts,
            )

        if other_parts:
            sample_parts = random.sample(other_parts, min(3, len(other_parts)))
            for cid in sample_parts:
                factor = Decimal(str(round(random.uniform(0.95, 1.12), 3)))
                cur.execute(
                    "UPDATE dbo.Czesci "
                    "SET KosztJednostkowy = CASE WHEN ROUND(KosztJednostkowy * ?, 2) >= 0 "
                    "THEN ROUND(KosztJednostkowy * ?, 2) ELSE KosztJednostkowy END "
                    "WHERE CzescID = ?",
                    factor,
                    factor,
                    cid,
                )

        # Zmiana cen katalogowych kilku aktywnych produktów
        cur.execute("SELECT ProduktID FROM dbo.Produkty WHERE Aktywny = 1")
        active_prods = [r[0] for r in cur.fetchall()]
        if active_prods:
            sample_prods = random.sample(active_prods, min(4, len(active_prods)))
            for pid in sample_prods:
                factor = Decimal(str(round(random.uniform(1.03, 1.10), 3)))
                cur.execute(
                    "UPDATE dbo.Produkty "
                    "SET CenaKatalogowa = ROUND(CenaKatalogowa * ?, 2) "
                    "WHERE ProduktID = ?",
                    factor,
                    pid,
                )

        stats.quarterly_price_updates += 1
        log.info("[%s] Wykonano kwartalną aktualizację cen w Czesci i Produkty.", dzien)


# =============================================================================
# TESTY WERYFIKACYJNE PO SYMULACJI
# =============================================================================

def run_post_simulation_tests(conn: pyodbc.Connection) -> None:     # Weryfikuje spójność danych, niezmienniki biznesowe i działanie widoków
    cur = conn.cursor()
    log.info("\n" + "=" * 70)
    log.info("RAPORT I TESTY WERYFIKACYJNE PO SYMULACJI")
    log.info("=" * 70)

    # 1. Liczba klientów i zamówień wg statusu
    cur.execute("SELECT TypKlienta, COUNT(*) FROM dbo.Klienci GROUP BY TypKlienta")
    log.info("Klienci wg typu %s", dict(cur.fetchall()))

    cur.execute("SELECT Status, COUNT(*) FROM dbo.Zamowienia GROUP BY Status ORDER BY COUNT(*) DESC")
    orders_by_status = cur.fetchall()
    log.info("Zamówienia wg statusu %s", dict(orders_by_status))

    cur.execute("SELECT Status, COUNT(*) FROM dbo.Platnosci GROUP BY Status ORDER BY COUNT(*) DESC")
    log.info("Płatności wg statusu %s", dict(cur.fetchall()))

    cur.execute(
        """
        SELECT Status,
               SUM(CASE WHEN ZamowienieID IS NULL THEN 1 ELSE 0 END) AS NaMagazyn,
               SUM(CASE WHEN ZamowienieID IS NOT NULL THEN 1 ELSE 0 END) AS PodZamowienie
        FROM dbo.ZleceniaProdukcyjne
        GROUP BY Status
        """
    )
    log.info("Zlecenia produkcyjne (Status: na_magazyn / pod_zamowienie):")
    for status, na_mag, pod_zam in cur.fetchall():
        log.info(f"  - {status}: {na_mag} / {pod_zam}")

    # 2. Sprawdzenie opóźnionych zleceń
    cur.execute(
        """
        SELECT COUNT(*)
        FROM dbo.ZleceniaProdukcyjne
        WHERE Status = 'ZAKONCZONE' AND DataZakonczenia > PlanowanyKoniec
        """
    )
    delayed_count = cur.fetchone()[0]
    log.info(f"\nZakończone zlecenia z opóźnieniem (> PlanowanyKoniec): {delayed_count}")

    # 3. Sprawdzenie sezonowości miesięcznej
    cur.execute(
        """
        SELECT FORMAT(DataZlozenia, 'yyyy-MM') AS Miesiac, COUNT(*) AS LiczbaZamowien
        FROM dbo.Zamowienia
        GROUP BY FORMAT(DataZlozenia, 'yyyy-MM')
        ORDER BY Miesiac
        """
    )
    log.info("\nZamówienia wg miesięcy:")
    for miesiac, cnt in cur.fetchall():
        log.info(f"  {miesiac}: {cnt}")

    # 4. Asercje integralności biznesowej
    checks = [
        (
            "Brak ujemnych stanów lub rezerwacji > stan fizyczny",
            "SELECT COUNT(*) FROM dbo.MagazynProduktow WHERE StanFizyczny < 0 OR Zarezerwowane < 0 OR Zarezerwowane > StanFizyczny",
        ),
        (
            "Brak przekroczeń mocy przerobowej w PlanProdukcji",
            "SELECT COUNT(*) FROM dbo.vw_ObciazenieMocy WHERE WolneRbh < 0",
        ),
        (
            "Brak rabatów przekraczających Ustawienia.MaxRabat",
            "SELECT COUNT(*) FROM dbo.Zamowienia z CROSS JOIN dbo.Ustawienia u WHERE z.Rabat > u.MaxRabat",
        ),
        (
            "Wszystkie wysłane zamówienia mają DataWysylki",
            "SELECT COUNT(*) FROM dbo.Zamowienia WHERE Status = 'WYSLANE' AND DataWysylki IS NULL",
        ),
    ]

    log.info("\nTesty niezmienników:")
    all_passed = True
    for name, sql in checks:
        cur.execute(sql)
        violations = cur.fetchone()[0]
        ok = violations == 0
        all_passed = all_passed and ok
        log.info(f"  [{'OK' if ok else 'FAIL'}] {name} (naruszeń: {violations})")

    # 5. Smoke-test kluczowych widoków raportowych
    views = [
        "dbo.vw_SprzedazKategorii",
        "dbo.vw_KosztyProdukcji",
        "dbo.vw_KosztyProdukcjiKategorii",
        "dbo.vw_StanMagazynu",
        "dbo.vw_ObciazenieMocy",
        "dbo.vw_PilnoscZamowien",
    ]
    log.info("\nSmoke-test widoków:")
    for view in views:
        cur.execute(f"SELECT COUNT(*) FROM {view}")
        cnt = cur.fetchone()[0]
        log.info(f"  [OK] {view}: {cnt} wierszy")

    if not all_passed:
        raise AssertionError("Co najmniej jeden test integralności zakończył się niepowodzeniem!")


# =============================================================================
# GŁÓWNA PĘTLA SYMULACJI
# =============================================================================

@contextmanager
def simulation_connection(mode: str, day: date):
    """Commit a daily simulation and its marker together. Keep backfill unchanged."""
    daily = mode == "daily"
    with closing(pyodbc.connect(CONN_STR, autocommit=not daily, timeout=15)) as conn:
        if not daily:
            yield conn
            return

        try:
            with closing(conn.cursor()) as cur:
                cur.execute("SET LOCK_TIMEOUT 30000")
                last_day = cur.execute(
                    """
                    SELECT MAX(BusinessDate)
                    FROM dbo.SimulationDays WITH (UPDLOCK, HOLDLOCK)
                    """
                ).fetchone()[0]
                if last_day is None:
                    raise RuntimeError("Missing simulation baseline. Run 08_simulation_days.sql.")

                previous = cur.execute(
                    "SELECT RunKind FROM dbo.SimulationDays WHERE BusinessDate = ?",
                    day,
                ).fetchone()

            if previous is not None:
                conn.rollback()
                log.info("ALREADY_DONE day=%s kind=%s", day, previous[0])
                yield None
                return

            if day < last_day:
                raise ValueError(f"Cannot insert {day} before the last simulated day {last_day}")
            if day > last_day + timedelta(days=1):
                log.warning("DATE_GAP last_day=%s requested_day=%s", last_day, day)

            log.info("SIMULATION_START day=%s", day)
            yield conn

            with closing(conn.cursor()) as cur:
                state, depth = cur.execute("SELECT XACT_STATE(), @@TRANCOUNT").fetchone()
                if state != 1 or depth != 1:
                    raise RuntimeError(f"Unexpected SQL transaction state={state} depth={depth}")
                cur.execute(
                    """
                    INSERT INTO dbo.SimulationDays (BusinessDate, RunKind, RunId)
                    VALUES (?, 'DAILY', ?)
                    """,
                    day, os.getenv("SIMULATION_RUN_ID"),
                )

            conn.commit()
        except BaseException:
            log.exception("SIMULATION_ERROR day=%s", day)
            try:
                conn.rollback()
            except pyodbc.Error:
                log.exception("ROLLBACK_ERROR day=%s", day)
            raise

        log.info("SIMULATION_COMMITTED day=%s", day)


def main() -> None:
    args = parse_args()
    end_date = args.date or END_DATE
    start_date = end_date if args.mode == "daily" else end_date - timedelta(days=args.days)

    stats = SimStats()
    log.info("Łączenie z bazą SQL Server...")

    with simulation_connection(args.mode, end_date) as conn:
        if conn is None:
            return

        max_rabat, payment_methods = ensure_prerequisites_and_calendar(conn, start_date, end_date)
        factory = DataFactory(conn, seed=RANDOM_SEED if args.mode == "backfill" else None)

        if args.mode == "backfill":
            # --- DZIEŃ 0: Klienci początkowi ---
            day_zero = start_date - timedelta(days=1)
            log.info(
                "Dzień 0 (%s): generowanie %d osób prywatnych i %d firm...",
                day_zero,
                INITIAL_INDIVIDUALS,
                INITIAL_COMPANIES,
            )
            for _ in range(INITIAL_INDIVIDUALS):
                add_client_with_addresses(conn, factory, "I", day_zero, stats)
            for _ in range(INITIAL_COMPANIES):
                add_client_with_addresses(conn, factory, "F", day_zero, stats)

        # Słowniki stanu symulacji przenoszonego między dniami
        deferred_due_dates: dict[str, date] = {}
        delayed_jobs: dict[int, date] = {}

        # --- PĘTLA GŁÓWNA: DZIEŃ PO DNIU ---
        dzien = start_date
        total_days = (end_date - start_date).days + 1
        log.info("Start symulacji: %s -> %s (%d dni)", start_date, end_date, total_days)

        cur = conn.cursor()

        while dzien <= end_date:
            # 1. Nowi klienci (30% szansy na 1-2 klientów)
            if random.random() < PROB_NEW_CLIENTS_DAILY:
                for _ in range(random.randint(1, 2)):
                    typ = "F" if random.random() < 0.35 else "I"
                    add_client_with_addresses(conn, factory, typ, dzien, stats)

            cur.execute(
                """
                SELECT p.ProduktID
                FROM dbo.Produkty p
                JOIN dbo.Kategorie k ON k.KategoriaID = p.KategoriaID
                WHERE p.Aktywny = 1 AND k.Aktywny = 1
                """
            )
            active_product_ids = [r[0] for r in cur.fetchall()]

            cur.execute(
                """
                SELECT k.KlientID, k.TypKlienta, a.AdresID
                FROM dbo.Klienci k
                JOIN dbo.Adresy a ON a.KlientID = k.KlientID
                """
            )
            client_addresses: dict[int, tuple[str, list[int]]] = {}
            for cid, ctype, aid in cur.fetchall():
                if cid not in client_addresses:
                    client_addresses[cid] = (ctype, [])
                client_addresses[cid][1].append(aid)
            client_ids = list(client_addresses.keys())
            # 2. Składanie zamówień 
            newly_created_orders: list[tuple[int, str]] = []
            if client_ids:
                num_orders = draw_daily_order_count(dzien)
                for _ in range(num_orders):
                    cid = random.choice(client_ids)
                    ctype, addr_ids = client_addresses[cid]
                    aid = random.choice(addr_ids)
                    zam_id = place_order(conn, cid, ctype, aid, active_product_ids, dzien, stats)
                    if zam_id is not None:
                        newly_created_orders.append((zam_id, ctype))

            # 3. Rabaty i płatności
            step_discounts_and_payments(
                conn,
                newly_created_orders,
                max_rabat,
                payment_methods,
                deferred_due_dates,
                dzien,
                stats,
            )

            # 4. Produkcja, wysyłki i rzadkie anulowania
            step_production_and_shipping(conn, delayed_jobs, dzien, stats)

            # 5. Zdarzenia okresowe 
            step_periodic_events(conn, dzien, stats)

            if dzien.day == 1 or dzien == end_date:
                log.info(
                    "Postęp [%s]: przyjęte zamówienia=%d, wysłane=%d, anulowane=%d",
                    dzien,
                    stats.orders_accepted,
                    stats.orders_shipped,
                    stats.orders_cancelled,
                )

            dzien += timedelta(days=1)

        log.info("Podsumowanie przed testami %s", stats)
        if stats.errors:
            log.warning("Zarejestrowane ostrzeżenia/odrzucenia z SQL Server:")
            for msg, cnt in stats.errors.most_common(10):
                log.warning("  (%dx) %s", cnt, msg)

        run_post_simulation_tests(conn)


if __name__ == "__main__":
    main()
