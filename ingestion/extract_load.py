import os
from pathlib import Path
from contextlib import closing

import pyodbc
import psycopg
from dotenv import load_dotenv
from psycopg import sql


# ==================================================
# TABLES CONFIGURATION
# ==================================================

TABLES_CONFIG = [
    {
        "source_table": "Kraje",
        "target_table": "kraje",
        "strategy": "full",
        "primary_key": ["KodISO"],
        "columns": {
            "KodISO": "kod_iso",
            "Nazwa": "nazwa"
        }
    },
    {
        "source_table": "PlanProdukcji",
        "target_table": "plan_produkcji",
        "strategy": "incremental",
        "primary_key": ["ZlecenieID", "Data"],
        "columns": {
            "ZlecenieID": "zlecenie_id",
            "Data": "data",
            "PrzydzieloneRbh": "przydzielone_rbh"
            }
    },
    {
        "source_table": "Kategorie",
        "target_table": "kategorie",
        "strategy": "full",
        "primary_key": ["KategoriaID"],
        "columns": {
            "KategoriaID": "kategoria_id",
            "Nazwa": "nazwa",
            "Opis": "opis",
            "Aktywny": "aktywny"
        }
    },
    {
        "source_table": "Ustawienia",
        "target_table": "ustawienia",
        "strategy": "full",
        "primary_key": ["UstawienieID"],
        "columns": {
            "UstawienieID": "ustawienie_id",
            "StawkaRbh": "stawka_rbh",
            "MaxRabat": "max_rabat",
            "DniDalekiTermin": "dni_daleki_termin"
        }
    },
    {
        "source_table": "TypyCzesci",
        "target_table": "typy_czesci",
        "strategy": "full",
        "primary_key": ["TypCzesciID"],
        "columns": {
            "TypCzesciID": "typ_czesci_id",
            "Nazwa": "nazwa",
            "RbhNaSztuke": "rbh_na_sztuke",
        }
    },
    {
        "source_table": "Czesci",
        "target_table": "czesci",
        "strategy": "incremental",
        "primary_key": ["CzescID"],
        "columns": {
            "CzescID": "czesc_id",
            "TypCzesciID": "typ_czesci_id",
            "Nazwa": "nazwa",
            "KosztJednostkowy": "koszt_jednostkowy"
        }
    },
    {
        "source_table": "Produkty",
        "target_table": "produkty",
        "strategy": "incremental",
        "primary_key": ["ProduktID"],
        "columns": {
            "ProduktID": "produkt_id",
            "KategoriaID": "kategoria_id",
            "Nazwa": "nazwa",
            "Opis": "opis",
            "CenaKatalogowa": "cena_katalogowa",
            "CzasMontazuRbh": "czas_montazu_rbh",
            "Aktywny": "aktywny"
        }
    },
    {
        "source_table": "SkladProduktu",
        "target_table": "sklad_produktu",
        "strategy": "full",
        "primary_key": ["ProduktID", "CzescID"],
        "columns": {
            "ProduktID": "produkt_id",
            "CzescID": "czesc_id",
            "Ilosc": "ilosc",
        }
    },
    {
        "source_table": "MagazynProduktow",
        "target_table": "magazyn_produktow",
        "strategy": "full",
        "primary_key": ["ProduktID"],
        "columns": {
            "ProduktID": "produkt_id",
            "StanFizyczny": "stan_fizyczny",
            "Zarezerwowane": "zarezerwowane",
            "Dostepne": "dostepne",
            "StanMinimalny": "stan_minimalny"
        }
    },
    {
        "source_table": "Klienci",
        "target_table": "klienci",
        "strategy": "incremental",
        "primary_key": ["KlientID"],
        "columns": {
            "KlientID": "klient_id",
            "TypKlienta": "typ_klienta",
            "Imie": "imie",
            "Nazwisko": "nazwisko",
            "NazwaFirmy": "nazwa_firmy",
            "NIP": "nip",
            "Email": "email",
            "Telefon": "telefon",
            "DataRejestracji": "data_rejestracji"
        }
    },
    {
        "source_table": "Adresy",
        "target_table": "adresy",
        "strategy": "incremental",
        "primary_key": ["AdresID"],
        "columns": {
            "AdresID": "adres_id",
            "KlientID": "klient_id",
            "Ulica": "ulica",
            "KodPocztowy": "kod_pocztowy",
            "Miasto": "miasto",
            "KodISO": "kod_iso",
            "CzyGlowny": "czy_glowny"
            
        }
    },
    {
        "source_table": "MetodyPlatnosci",
        "target_table": "metody_platnosci",
        "strategy": "full",
        "primary_key": ["MetodaID"],
        "columns": {
            "MetodaID": "metoda_id",
            "Nazwa": "nazwa",
            "CzyOdroczona": "czy_odroczona"
            
        }
    },
    {
        "source_table": "Zamowienia",
        "target_table": "zamowienia",
        "strategy": "incremental",
        "primary_key": ["ZamowienieID"],
        "columns": {
            "ZamowienieID": "zamowienie_id",
            "KlientID": "klient_id",
            "AdresDostawyID": "adres_dostawy_id",
            "DataZlozenia": "data_zlozenia",
            "WymaganyTermin": "wymagany_termin",
            "PlanowanyTermin": "planowany_termin",
            "DataWysylki": "data_wysylki",
            "Rabat": "rabat",
            "KosztWysylki": "koszt_wysylki",
            "Status": "status"
            
        }
    },
    {
        "source_table": "PozycjeZamowienia",
        "target_table": "pozycje_zamowienia",
        "strategy": "incremental",
        "primary_key": ["ZamowienieID", "ProduktID"],
        "columns": {
            "ZamowienieID": "zamowienie_id",
            "ProduktID": "produkt_id",
            "Ilosc": "ilosc",
            "CenaJednostkowa": "cena_jednostkowa",
            "IloscZMagazynu": "ilosc_z_magazynu",
            "IloscDoProdukcji": "ilosc_do_produkcji"
            
        }
    },
    {
        "source_table": "Platnosci",
        "target_table": "platnosci",
        "strategy": "incremental",
        "primary_key": ["PlatnoscID"],
        "columns": {
            "PlatnoscID": "platnosc_id",
            "ZamowienieID": "zamowienie_id",
            "MetodaID": "metoda_id",
            "Kwota": "kwota",
            "DataUtworzenia": "data_utworzenia",
            "DataZaksiegowania": "data_zaksiegowania",
            "Status": "status",
            "IdTransakcji": "id_transakcji"
            
        }
    },
    {  
        "source_table": "KalendarzProdukcji",
        "target_table": "kalendarz_produkcji",
        "strategy": "full",
        "primary_key": ["Data"],
        "columns": {
            "Data": "data",
            "DostepneRbh": "dostepne_rbh",
            "Uwagi": "uwagi"
        }
    },
    {  
        "source_table": "ZleceniaProdukcyjne",
        "target_table": "zlecenia_produkcyjne",
        "strategy": "incremental",
        "primary_key": ["ZlecenieID"],
        "columns": {
            "ZlecenieID": "zlecenie_id",
            "ProduktID": "produkt_id",
            "ZamowienieID": "zamowienie_id",
            "Ilosc": "ilosc",
            "KosztJednostkowy": "koszt_jednostkowy",
            "RbhNaSztuke": "rbh_na_sztuke",
            "WymaganeRbh": "wymagane_rbh",
            "DataUtworzenia": "data_utworzenia",
            "PlanowanyStart": "planowany_start",
            "PlanowanyKoniec": "planowany_koniec",
            "DataZakonczenia": "data_zakonczenia",
            "Status": "status",
        }
    },

]






# ==================================================
# ENVIRONMENT CONFIGURATION
# ==================================================

BASE_DIR = Path(__file__).resolve().parent.parent

load_dotenv(BASE_DIR / ".env")


# ==================================================
# MS SQL SERVER CONFIGURATION
# ==================================================

MSSQL_DRIVER = os.getenv("MSSQL_DRIVER", "ODBC Driver 18 for SQL Server")
MSSQL_SERVER = os.getenv("MSSQL_SERVER", r"localhost\SQLEXPRESS")
MSSQL_DATABASE = os.getenv("MSSQL_DATABASE", "FurnitureSourceDB")
MSSQL_TRUSTED = os.getenv("MSSQL_TRUSTED_CONNECTION", "yes")
MSSQL_USER = os.getenv("MSSQL_USER")
MSSQL_PASSWORD = os.getenv("MSSQL_PASSWORD")
MSSQL_TRUST_CERT = os.getenv("MSSQL_TRUST_SERVER_CERTIFICATE", "no")


if MSSQL_TRUSTED.lower() in ("yes", "true", "1"):
    MSSQL_CONN_STR = (
    f"DRIVER={{{MSSQL_DRIVER}}};"
    f"SERVER={MSSQL_SERVER};"
    f"DATABASE={MSSQL_DATABASE};"
    "Trusted_Connection=yes;"
    "Encrypt=yes;"
    f"TrustServerCertificate={MSSQL_TRUST_CERT};"
    )
else:
    if not MSSQL_USER or not MSSQL_PASSWORD:
        raise ValueError("Missing SQL Server credentials")
    MSSQL_CONN_STR = (
        f"DRIVER={{{MSSQL_DRIVER}}};"
        f"SERVER={MSSQL_SERVER};"
        f"DATABASE={MSSQL_DATABASE};"
        f"UID={MSSQL_USER};"
        f"PWD={MSSQL_PASSWORD};"
        "Encrypt=yes;"
        f"TrustServerCertificate={MSSQL_TRUST_CERT};"
    )

# ==================================================
# POSTGRESQL CONFIGURATION
# ==================================================

PG_CONFIG = {
    "host": os.environ["PG_HOST"],
    "port": int(os.environ["PG_PORT"]),
    "dbname": os.environ["PG_DB"],
    "user": os.environ["PG_USER"],
    "password": os.environ["PG_PASSWORD"]
}


# ==================================================
# DATABASE CONNECTIONS
# ==================================================

def get_mssql_connection():
    return pyodbc.connect(MSSQL_CONN_STR, timeout=10)


def get_postgres_connection():
    return psycopg.connect(**PG_CONFIG, connect_timeout=10)

# ==================================================
# CONNECTION TESTS
# ==================================================

def test_connections():

    with closing(get_mssql_connection()) as source:
        cursor = source.cursor()

        cursor.execute("SELECT DB_NAME()")
        database = cursor.fetchone()[0]

        print(f"MS SQL Server connected: {database}")
        cursor.execute("SELECT COUNT(*) FROM dbo.Produkty;")
        source_products = cursor.fetchone()[0]

        print(f"Source products: {source_products}")

    with get_postgres_connection() as target:
        cursor = target.cursor()

        cursor.execute("SELECT current_database()")
        database = cursor.fetchone()[0]

        print(f"PostgreSQL connected: {database}")
        cursor.execute("SELECT COUNT(*) FROM raw.produkty;")
        target_products = cursor.fetchone()[0]

        print(f"Target products: {target_products}")


# ==================================================
# DATA EXTRACTION
# ==================================================

def extract_full(table: dict) -> list[tuple]:

    source_table = table["source_table"]
    source_columns = list(table["columns"].keys())

    columns = ", ".join(
        f"[{column}]" for column in source_columns
    )

    query = f"SELECT {columns} FROM dbo.[{source_table}]"

    with closing(get_mssql_connection()) as source:
        cursor = source.cursor()
        cursor.execute(query)

        rows = [tuple(row) for row in cursor]

    return rows


# ==================================================
# WATERMARK MANAGEMENT
# ==================================================

def save_watermark(cur, name, version, upserted, deleted):

    cur.execute("""
        INSERT INTO raw.etl_watermarks (
            table_name,
            last_sync_version,
            last_run_at,
            rows_upserted,
            rows_deleted
        )
        VALUES (%s, %s, NOW(), %s, %s)

        ON CONFLICT (table_name)
        DO UPDATE SET
            last_sync_version = EXCLUDED.last_sync_version,
            last_run_at       = EXCLUDED.last_run_at,
            rows_upserted     = EXCLUDED.rows_upserted,
            rows_deleted      = EXCLUDED.rows_deleted
    """, (name, version, upserted, deleted))



# ==================================================
# FULL LOAD
# ==================================================

def full_load(table: dict) -> int:

    if table["strategy"] != "full":
        raise ValueError("Ta tabela wymaga strategii incremental")

    rows = extract_full(table)

    target = sql.Identifier("raw", table["target_table"])

    columns = sql.SQL(", ").join(
        sql.Identifier(col)
        for col in table["columns"].values()
    )

    copy_query = sql.SQL(
        "COPY {} ({}) FROM STDIN"
    ).format(target, columns)

    with get_postgres_connection() as conn, conn.cursor() as cur:
        if conn.info.dbname != "furniture_dwh":
            raise ValueError("Sprawdź PG_DB w .env")
        cur.execute(
            sql.SQL("TRUNCATE TABLE {}").format(target)
        )
        with cur.copy(copy_query) as copy:
            for row in rows:
                copy.write_row(row)
        save_watermark(
            cur,
            table["source_table"],
            None,
            len(rows),
            0
        )

    return len(rows)





# ==================================================
# MAIN
# ==================================================

if __name__ == "__main__":

    only_table = "Kraje"

    total_rows = 0
    total_tables = 0

    print("=" * 60)
    print("FULL LOAD - MS SQL SERVER -> POSTGRESQL")
    print("=" * 60)

    for table in TABLES_CONFIG:

        if table["strategy"] != "full":
            continue

        if only_table is not None and table["source_table"] != only_table:
            continue

        row_count = full_load(table)

        total_rows += row_count
        total_tables += 1

        print(
            f"{table['source_table']:<25} | "
            f"Loaded: {row_count}"
        )

    print("=" * 60)
    print(f"Total tables: {total_tables}")
    print(f"Total rows:   {total_rows}")
    print("=" * 60)