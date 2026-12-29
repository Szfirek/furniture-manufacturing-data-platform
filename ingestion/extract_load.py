import os
import logging
from pathlib import Path
from contextlib import closing
import pyodbc
import psycopg
from dotenv import load_dotenv
from psycopg import sql
import argparse
from datetime import date
from uuid import uuid4
import time



# ==================================================
# LOGGING
# ==================================================

logger = logging.getLogger(__name__)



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

        logger.info(f"MS SQL Server connected: {database}")
        cursor.execute("SELECT COUNT(*) FROM dbo.Produkty;")
        source_products = cursor.fetchone()[0]

        logger.info(f"Source products: {source_products}")

    with get_postgres_connection() as target:
        cursor = target.cursor()

        cursor.execute("SELECT current_database()")
        database = cursor.fetchone()[0]

        logger.info(f"PostgreSQL connected: {database}")
        cursor.execute("SELECT COUNT(*) FROM raw.produkty;")
        target_products = cursor.fetchone()[0]

        logger.info(f"Target products: {target_products}")


# ==================================================
# DATA EXTRACTION
# ==================================================

def read_all_rows(cur, table: dict) -> list[tuple]:

    columns = ", ".join(
        f"[{column}]" for column in table["columns"]
    )

    query = (
        f"SELECT {columns} "
        f"FROM dbo.[{table['source_table']}]"
    )

    cur.execute(query)

    return [tuple(row) for row in cur]


def extract_full(table: dict) -> list[tuple]:

    with closing(get_mssql_connection()) as source:
        return read_all_rows(source.cursor(), table)


# ==================================================
# CHANGE TRACKING
# ==================================================

def get_current_version(cursor) -> int:

    cursor.execute(
        "SELECT CHANGE_TRACKING_CURRENT_VERSION()"
    )

    version = cursor.fetchone()[0]

    if version is None:
        raise RuntimeError(
            "Change Tracking is not enabled for the database"
        )

    return version


def get_min_valid_version(cursor, table_name: str) -> int:

    query = """
        SELECT CHANGE_TRACKING_MIN_VALID_VERSION(
            OBJECT_ID(?, 'U')
        )
    """

    cursor.execute(query, f"dbo.{table_name}")

    version = cursor.fetchone()[0]

    if version is None:
        raise RuntimeError(
            f"Cannot obtain Change Tracking version for {table_name}"
        )

    return version

def check_change_tracking():

    with closing(get_mssql_connection()) as source:

        cursor = source.cursor()

        cursor.execute(
            "SET TRANSACTION ISOLATION LEVEL SNAPSHOT"
        )

        try:
            current_version = get_current_version(cursor)

            logger.info("=" * 60)
            logger.info("CHANGE TRACKING STATUS")
            logger.info("=" * 60)

            logger.info(f"Current version: {current_version}")
            logger.info("-" * 60)

            for table in TABLES_CONFIG:

                if table["strategy"] != "incremental":
                    continue

                table_name = table["source_table"]

                min_version = get_min_valid_version(
                    cursor,
                    table_name
                )

                logger.info(
                    f"{table_name:<25} | "
                    f"Min valid version: {min_version}"
                )

            source.commit()

        except Exception:
            source.rollback()
            raise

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
def get_watermarks() -> dict:

    with get_postgres_connection() as conn:

        if conn.info.dbname != "furniture_dwh":
            raise ValueError("Sprawdź PG_DB w .env")

        cursor = conn.cursor()

        cursor.execute("""
            SELECT
                table_name,
                last_sync_version
            FROM raw.etl_watermarks
        """)

        return dict(cursor.fetchall())



# ==================================================
# RAW TABLE REPLACEMENT
# ==================================================

def replace_raw(table: dict, rows: list[tuple], version) -> int:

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
            version,
            len(rows),
            0
        )

    return len(rows)


# ==================================================
# FULL LOAD
# ==================================================

def full_load(table: dict) -> int:

    if table["strategy"] != "full":
        raise ValueError("Ta tabela wymaga strategii incremental")

    rows = extract_full(table)

    return replace_raw(table, rows, None)



# ==================================================
# INCREMENTAL LOAD
# ==================================================


def build_change_query(table):
    name = table["source_table"]
    pk = table["primary_key"]

    fields = ", ".join(
        f"ct.[{col}]" if col in pk else f"s.[{col}]"
        for col in table["columns"]
    )
    join_on = " AND ".join(f"s.[{key}] = ct.[{key}]" for key in pk)

    return f"""
        DECLARE @last_version bigint = ?;
        SELECT ct.SYS_CHANGE_OPERATION, {fields}
        FROM CHANGETABLE(CHANGES dbo.[{name}], @last_version) AS ct
        LEFT JOIN dbo.[{name}] AS s ON {join_on}
    """


def extract_changes(cursor, table, last_version):
    source_columns = list(table["columns"])
    key_indices = [source_columns.index(key) for key in table["primary_key"]]
    upserts, deletes = [], []

    cursor.execute(build_change_query(table), last_version)
    for row in cursor:
        operation, *values = row
        if operation in ("I", "U"):
            upserts.append(tuple(values))
        elif operation == "D":
            deletes.append(tuple(values[i] for i in key_indices))
        else:
            raise ValueError(f"Nieznana operacja Change Tracking: {operation}")

    return upserts, deletes


def upsert_rows(cur, table, rows):
    if not rows:
        return

    target = sql.Identifier("raw", table["target_table"])
    columns = list(table["columns"].values())
    keys = [table["columns"][key] for key in table["primary_key"]]
    assignments = [
        sql.SQL("{0} = EXCLUDED.{0}").format(sql.Identifier(col))
        for col in columns if col not in keys
    ]
    assignments.append(sql.SQL("_loaded_at = NOW()"))

    query = sql.SQL("""
        INSERT INTO {} ({}) VALUES ({})
        ON CONFLICT ({}) DO UPDATE SET {}
    """).format(
        target,
        sql.SQL(", ").join(map(sql.Identifier, columns)),
        sql.SQL(", ").join(sql.Placeholder() for _ in columns),
        sql.SQL(", ").join(map(sql.Identifier, keys)),
        sql.SQL(", ").join(assignments),
    )
    cur.executemany(query, rows)


def delete_rows(cur, table, rows):
    if not rows:
        return

    target = sql.Identifier("raw", table["target_table"])
    keys = [table["columns"][key] for key in table["primary_key"]]
    where = sql.SQL(" AND ").join(
        sql.SQL("{} = %s").format(sql.Identifier(key)) for key in keys
    )
    cur.executemany(sql.SQL("DELETE FROM {} WHERE {}").format(target, where), rows)


def apply_changes(table, upserts, deletes, current_version):
    with get_postgres_connection() as conn, conn.cursor() as cur:
        if conn.info.dbname != "furniture_dwh":
            raise ValueError("Sprawdź PG_DB w .env")

        upsert_rows(cur, table, upserts)
        delete_rows(cur, table, deletes)

        save_watermark(
            cur, table["source_table"], current_version, len(upserts), len(deletes)
        )


def select_mode(last, minimum, current):
    if minimum is None or current is None:
        raise RuntimeError("Brak wersji CT. Sprawdź konfigurację i uprawnienia.")
    if last is None:
        return "INITIAL"
    if last > current:
        raise RuntimeError(f"Watermark {last} przekracza wersję źródła {current}. Sprawdź bazę.")
    if last < minimum:
        return "RESYNC"
    if last == current:
        return "NO CHANGES"
    return "DELTA"


def read_batches(tables, versions, initial_only=False):
    tracked = [t["source_table"] for t in tables if t["strategy"] == "incremental"]
    batches = []

    with closing(get_mssql_connection()) as source:
        source.autocommit = True
        cursor = source.cursor()
        cursor.execute("SET NOCOUNT ON")
        if tracked:
            cursor.execute("SET TRANSACTION ISOLATION LEVEL SNAPSHOT")
        source.autocommit = False

        try:
            minimum = {n: get_min_valid_version(cursor, n) for n in tracked}
            current = get_current_version(cursor) if tracked else None

            for table in tables:
                name = table["source_table"]
                last = versions.get(name)
                mode, version = "FULL", None

                if table["strategy"] == "incremental":
                    mode = select_mode(last, minimum[name], current)
                    version = current
                    if mode == "RESYNC":
                        logger.warning("%s | RESYNC | Last version: %d | Minimum valid version: %d | Full synchronization required",name, last, minimum[name])  
                    if initial_only and mode in ("NO CHANGES", "DELTA"):
                        logger.info("%s | SKIP | istnieje ważny watermark %s", name, last)                        
                        continue
                elif table["strategy"] != "full":
                    raise ValueError(f"Nieznana strategia dla {name}")

                if mode in ("FULL", "INITIAL", "RESYNC"):
                    upserts, deletes = read_all_rows(cursor, table), []
                elif mode == "DELTA":
                    upserts, deletes = extract_changes(cursor, table, last)
                else:
                    upserts, deletes = [], []

                batches.append((table, mode, version, upserts, deletes))

            source.commit()
        except Exception:
            source.rollback()
            raise

    return batches


def run_pipeline(only_table=None, *, incremental_only=False, dry_run=False, initial_only=False):
    pipeline_start = time.perf_counter()
    stage = "INITIALIZATION"
    current_table = None
    committed_tables = 0
    last_committed = None
    logger.info("Dry-run status: %s", dry_run)
    logger.info("Incremental only: %s", incremental_only)
    logger.info("Initial only: %s", initial_only)
    logger.info("Selected table: %s", only_table)

    try:
        logger.info("Starting data ingestion pipeline")
        stage = "VALIDATION"
        tables = [
            t for t in TABLES_CONFIG
            if (only_table is None or t["source_table"] == only_table)
            and (not (incremental_only or initial_only) or t["strategy"] == "incremental")
        ]
        if not tables:
            raise ValueError(f"Nie znaleziono tabeli dla tego wyboru: {only_table}")
        
        logger.info("Selected tables: %d", len(tables))
        stage = "CONNECTION"
        with get_postgres_connection() as guard:
            if guard.info.dbname != "furniture_dwh":
                raise ValueError("Sprawdź PG_DB w .env")
            guard.autocommit = True
            if not dry_run:
                stage = "LOCK"
                locked = guard.execute("SELECT pg_try_advisory_lock(87342109)").fetchone()[0]
                if not locked:
                    raise RuntimeError("Trwa już inna synchronizacja.")

            stage = "WATERMARKS"
            versions = get_watermarks()
            stage = "EXTRACT"
            extract_start = time.perf_counter()
            batches = read_batches(tables, versions, initial_only)
            extract_duration = time.perf_counter() - extract_start
            logger.info("Data extraction completed in %.3f seconds",extract_duration)

            total_batches = len(batches)
            skipped_tables = len(tables) - total_batches

            total_upserts = 0
            total_deletes = 0
            for index, (table, mode, version, upserts, deletes) in enumerate(batches, start=1):
                name = table["source_table"]
                current_table = name
                stage = "PLAN" if dry_run else "LOAD"
                logger.info("[%d/%d] Processing table: %s | Mode: %s",index,total_batches,name,mode)
                if not dry_run:
                    load_start = time.perf_counter()
                    if mode in ("FULL", "INITIAL", "RESYNC"):
                        replace_raw(table, upserts, version)
                        load_duration = time.perf_counter()
                    else:
                        apply_changes(table, upserts, deletes, version)
                        load_duration = time.perf_counter()
                    committed_tables += 1
                    last_committed = name
                    load_time = load_duration - load_start
                    logger.info("%s loaded in %.3f seconds", name,load_time)

                total_upserts += len(upserts)
                total_deletes += len(deletes)
                status = "PLAN" if dry_run else "OK"
                logger.info("%s | %-22s | %-10s | upsert=%d | delete=%d | CT %s -> %s",status,name,mode,len(upserts),len(deletes),versions.get(name),version)
            current_table = None
        pipeline_duration = time.perf_counter() - pipeline_start
        stage = "SUMMARY"
        logger.info("=" * 50)
        logger.info("PIPELINE SUMMARY")
        logger.info("=" * 50)
        logger.info("Selected tables: %d", len(tables))
        logger.info("Skipped tables: %d", skipped_tables)
        logger.info("Committed tables: %d", committed_tables)
        logger.info("Total upsert rows: %d", total_upserts)
        logger.info("Total delete operations: %d", total_deletes)
        logger.info("Last committed table: %s", last_committed)
        logger.info("Pipeline duration: %.3f seconds", pipeline_duration)
        logger.info("=" * 50)
        logger.info("Pipeline completed successfully")
        logger.info("=" * 50)
    except Exception as exc:
        pipeline_duration = time.perf_counter() - pipeline_start
        logger.error("=" * 50)
        logger.error("PIPELINE FAILED")
        logger.error("=" * 50)
        logger.error("Stage: %s", stage)
        logger.error("Current table: %s", current_table)
        logger.error("Last committed table: %s",last_committed)
        logger.error("Committed tables: %d", committed_tables)
        logger.error("Error type: %s", type(exc).__name__)
        logger.error("Pipeline duration: %.3f", pipeline_duration)
        logger.error("=" * 50)
        raise

def run_initial_load(only_table=None):
    run_pipeline(only_table, initial_only=True)


# ==================================================
# MAIN
# ==================================================

def main() -> int:    
    run_id = uuid4().hex[:10]
    log_dir = BASE_DIR / "logs"
    log_dir.mkdir(exist_ok=True)
    log_file = log_dir / f"ingestion_{date.today().isoformat()}.log"
    logging.basicConfig(
        level=logging.INFO,
        format=f"%(asctime)s | %(levelname)s | RUN_ID={run_id} | %(message)s",        
        datefmt="%Y-%m-%d %H:%M:%S",
        handlers=[
            logging.StreamHandler(),
            logging.FileHandler(log_file, mode="a", encoding="utf-8")
        ]
    )
    parser = argparse.ArgumentParser(description="MS SQL Server → PostgreSQL raw")
    parser.add_argument("--table", choices=[t["source_table"] for t in TABLES_CONFIG])
    parser.add_argument("--incremental-only", action="store_true", help="Tylko tabele z CT")
    parser.add_argument("--dry-run", action="store_true", help="Odczytaj dane bez zapisu")
    args = parser.parse_args()
    try:
        run_pipeline(args.table, incremental_only=args.incremental_only, dry_run=args.dry_run)
        return 0
    except KeyboardInterrupt:
        logger.warning("Pipeline interrupted by user")
        return 130
    except Exception:
        return 1

if __name__ == "__main__":
    raise SystemExit(main())

