from __future__ import annotations
import argparse
import copy
import json
import logging
import os
from datetime import datetime
from decimal import Decimal
from contextlib import closing
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from uuid import uuid4

import yaml
from dotenv import dotenv_values

HERE = Path(__file__).resolve().parent
LOG = logging.getLogger("scd2")
DB = "furniture_dwh"
TRACKED = {
    "snp_products": ("produkty", "produkt_id", ("cena_katalogowa", "czas_montazu_rbh", "aktywny")),
    "snp_parts": ("czesci", "czesc_id", ("koszt_jednostkowy",)),
}
VARIANTS = ("", "_business")
STEPS = [
    ("01_setup.sql", "Stan początkowy"),
    (None, "Powtórzenie bez zmian"),
    ("02_reload.sql", "Zmiana wyłącznie _loaded_at"),
    ("03_prices.sql", "Cena 599 -> 649, koszt 110 -> 121"),
    (None, "Powtórzenie po zmianie ceny i kosztu"),
    ("04_assembly.sql", "Tylko montaż 0.50 -> 0.75"),
    ("05_inactive.sql", "Tylko dezaktywacja produktu"),
]


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def definitions(root):
    path = root / "dbt_project" / "snapshots" / "snapshots.yml"
    doc = yaml.safe_load(path.read_text(encoding="utf-8-sig"))
    chosen = []
    for name, (table, key, columns) in TRACKED.items():
        matches = [s for s in doc["snapshots"] if s["name"] == name]
        require(len(matches) == 1, f"Brak jednoznacznej definicji {name} w {path}.")
        src = matches[0]
        cfg = src["config"]
        require(src["relation"] == f"source('raw', '{table}')", f"{name}: zmienione źródło.")
        expected = {"unique_key": key, "strategy": "check", "hard_deletes": "invalidate"}
        require(set(cfg) == set(expected) | {"check_cols"} and
                all(cfg[k] == v for k, v in expected.items()) and
                sorted(cfg["check_cols"]) == sorted(columns),
                f"{name}: definicja różni się od założeń punktu 7. Sprawdź snapshots.yml.")
        spec = {"name": name, "relation": src["relation"], "config": copy.deepcopy(cfg)}
        chosen.append(spec)
        # Controlled comparison: only the extra lab snapshot uses the simulated date.
        variant = copy.deepcopy(spec)
        variant["name"] += "_business"
        variant["config"]["updated_at"] = "effective_at"
        chosen.append(variant)
    return chosen


def write_project(folder, base, specs):
    def write(relative_path, obj):
        path = folder / relative_path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(yaml.safe_dump(obj, sort_keys=False), encoding="utf-8")

    write("dbt_project.yml", {
        "name": "scd_lab", "version": "1.0.0", "config-version": 2, "profile": "scd_lab",
        "snapshots": {"scd_lab": {"+schema": "snapshots"}},
    })
    write("profiles.yml", {"scd_lab": {"target": "lab", "outputs": {"lab": {
        "type": "postgres", "dbname": DB, "schema": base, "threads": 1,
        "host": "{{ env_var('LAB_PG_HOST') }}", "port": "{{ env_var('LAB_PG_PORT') | int }}",
        "user": "{{ env_var('LAB_PG_USER') }}", "password": "{{ env_var('DBT_ENV_SECRET_LAB_PASSWORD') }}",
        "connect_timeout": 10,
    }}}})
    write("models/sources.yml", {"version": 2, "sources": [{
        "name": "raw", "schema": base, "tables": [{"name": t[0]} for t in TRACKED.values()]
    }]})
    write("snapshots/snapshots.yml", {"version": 2, "snapshots": specs})


def verify_manifest(folder, base, specs):
    manifest = json.loads((folder / "target" / "manifest.json").read_text(encoding="utf-8"))
    nodes = list(manifest["nodes"].values())
    sources = list(manifest["sources"].values())
    require(len(nodes) == 4 and {n["alias"] for n in nodes} == {s["name"] for s in specs}
            and all(n["resource_type"] == "snapshot" and n["database"] == DB
                    and n["schema"] == base + "_snapshots" for n in nodes),
            "Nieoczekiwany cel zapisu w manifeście. Test przerwany.")
    require(len(sources) == 2 and {s["identifier"] for s in sources} == {"produkty", "czesci"}
            and all(s["database"] == DB and s["schema"] == base for s in sources),
            "Źródło spoza laboratorium. Test przerwany.")


def dbt(executable, folder, env, command):
    args = [executable, command, "--project-dir", str(folder), "--profiles-dir", str(folder),
            "--target", "lab", "--no-partial-parse"]
    subprocess.run(args, cwd=folder, env=env, check=True)


def expected_versions(name, step):
    if name == "snp_products":
        events = [
            (1, "2026-03-01", (Decimal("599"), Decimal("0.50"), True)),
            (4, "2026-04-02", (Decimal("649"), Decimal("0.50"), True)),
            (6, "2026-07-02", (Decimal("649"), Decimal("0.75"), True)),
            (7, "2026-10-02", (Decimal("649"), Decimal("0.75"), False)),
        ]
    else:
        events = [(1, "2026-03-01", (Decimal("110"),)),
                  (4, "2026-04-02", (Decimal("121"),))]
    return [(datetime.fromisoformat(d), vals) for n, d, vals in events if n <= step]


def check_history(name, variant, step, rows, previous):
    label = name + variant
    events = expected_versions(name, step)
    changed = [r for r in rows if r[0] == 1]
    control = [r for r in rows if r[0] == 2]
    require(len(changed) == len(events) and len(control) == 1 and len(rows) == len(events)+1,
            f"{label}: niewłaściwa liczba wersji.")
    require(all(r[1] and r[2] is not None for r in rows) and len({r[1] for r in rows}) == len(rows),
            f"{label}: brakuje daty lub identyfikatora wersji bądź identyfikator się powtarza.")
    require(control[0][3] is None and changed[-1][3] is None, f"{label}: brak otwartej wersji.")
    for i, (row, (date, values)) in enumerate(zip(changed, events)):
        require(row[4:] == values, f"{label}: inne wartości niż oczekiwane w wersji {i+1}.")
        if variant:
            require(row[2].replace(tzinfo=None) == date, f"{label}: błędna data biznesowa.")
        if i+1 < len(changed):
            require(row[3] == changed[i+1][2] and row[3] > row[2],
                    f"{label}: luka, odwrócony przedział lub nakładanie wersji.")
    if previous is not None:
        require(control == [r for r in previous if r[0] == 2], f"{label}: zmiana rekordu kontrolnego.")
        old = [r for r in previous if r[0] == 1]
        if len(old) == len(changed):
            require(rows == previous, f"{label}: ponowne wykonanie zmieniło historię.")
        else:
            require(changed[:-2] == old[:-1] and changed[-2][:3] == old[-1][:3]
                    and changed[-2][4:] == old[-1][4:], f"{label}: stara wersja została nadpisana.")


def read_history(cur, target, name, variant):
    _, key, fields = TRACKED[name]
    cur.execute(f"select {key}, dbt_scd_id, dbt_valid_from, dbt_valid_to, {', '.join(fields)} "
                f"from {target}.{name}{variant} order by {key}, dbt_valid_from, dbt_scd_id")
    return cur.fetchall()


def check_boundary(cur, target, name):
    _, key, fields = TRACKED[name]
    for instant, index in [("2026-04-01 23:59:59", 0), ("2026-04-02 00:00:00", 1)]:
        when = datetime.fromisoformat(instant)
        cur.execute(f"select {fields[0]} from {target}.{name}_business "
                    f"where {key} = 1 and dbt_valid_from <= %s "
                    "and (dbt_valid_to is null or %s < dbt_valid_to)", (when, when))
        expect = expected_versions(name, 4)[index][1][0]
        require(cur.fetchall() == [(expect,)], f"{name}: błąd na granicy przedziału {instant}.")
        LOG.info("  %s | %s | %s", name, instant, expect)


def cleanup(conn, base, target, specs):
    with conn:
        with conn.cursor() as cur:
            cur.execute("set local lock_timeout = '4s'")
            for spec in specs:
                cur.execute(f"drop table if exists {target}.{spec['name']} restrict")
            cur.execute(f"drop table if exists {base}.produkty, {base}.czesci restrict")
            cur.execute(f"drop schema {target}, {base} restrict")
    LOG.info("Usunięto obiekty ćwiczeniowe.")


def exercise(conn, base, folder, env, executable, specs, step_mode):
    target = base + "_snapshots"
    LOG.info("Schematy ćwiczeniowe: %s i %s", base, target)
    with conn:
        with conn.cursor() as cur:
            cur.execute("select current_database()")
            require(cur.fetchone()[0] == DB, "Nieoczekiwana baza.")
            cur.execute(f"create schema {base}")
            cur.execute(f"create schema {target}")
    history = {}
    full_rows = {}
    loaded_before = None
    try:
        for index, (filename, description) in enumerate(STEPS, 1):
            LOG.info("\n%d/7  %s", index, description)
            if filename:
                LOG.info("  Dane: sql/%s", filename)
                sql = (HERE / "sql" / filename).read_text(encoding="utf-8")
                with conn:
                    with conn.cursor() as cur:
                        cur.execute(sql.replace("__LAB__", base))
            if index in (2, 3):
                with conn:
                    with conn.cursor() as cur:
                        cur.execute(f"select _loaded_at from {base}.produkty where produkt_id=1 "
                                    f"union all select _loaded_at from {base}.czesci where czesc_id=1")
                        stamps = sorted(row[0] for row in cur.fetchall())
                        if index == 3:
                            require(len(stamps) == 2 and min(stamps) > max(loaded_before),
                                    "Nie udało się zmienić _loaded_at w obu źródłach.")
                        loaded_before = stamps
            dbt(executable, folder, env, "snapshot")
            with conn:
                with conn.cursor() as cur:
                    for name in TRACKED:
                        for variant in VARIANTS:
                            key = name + variant
                            rows = read_history(cur, target, name, variant)
                            check_history(name, variant, index, rows, history.get(key))
                            cur.execute(f"select * from {target}.{key} order by dbt_scd_id")
                            all_columns = cur.fetchall()
                            if index in (2, 3, 5):
                                require(full_rows[key] == all_columns, f"{key}: zmiana przy powtórzeniu.")
                            full_rows[key] = all_columns
                            history[key] = rows
                            latest = [r for r in rows if r[0] == 1][-1]
                            LOG.info("  %-23s wersje: %d | otwarte: %d | ID 1 od %s | wartość %s",
                                     key, len(rows), sum(r[3] is None for r in rows), latest[2], latest[4])
                        if index == 4:
                            check_boundary(cur, target, name)
            LOG.info("  OK  %s", description)
            if step_mode:
                LOG.info("pgAdmin: select * from %s.snp_products order by produkt_id, dbt_valid_from;", target)
                LOG.info("pgAdmin: select * from %s.snp_products_business order by produkt_id, dbt_valid_from;", target)
                input("Enter kończy ćwiczenie i sprząta: " if index == 7 else "Enter przechodzi do następnej próby: ")
    finally:
        try:
            cleanup(conn, base, target, specs)
        except Exception:
            LOG.error("Sprawdź pozostałości w %s oraz %s. Sprzątanie zatrzymano.", base, target)
            raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--step", action="store_true", help="Pauza po każdej próbie.")
    parser.add_argument("--check-config", action="store_true", help="Tylko lokalne sprawdzenie pliku YAML.")
    args = parser.parse_args()
    root = Path.cwd()
    specs = definitions(root)
    LOG.info("OK: obie definicje snapshotów odpowiadają punktowi 7.")
    if args.check_config:
        return
    import psycopg2
    values = {**dotenv_values(root / ".env"), **os.environ}
    for key in ("PG_HOST", "PG_PORT", "PG_DB", "PG_USER", "PG_PASSWORD"):
        require(values.get(key), f"Uzupełnij {key} w .env.")
    require(values["PG_DB"] == DB, "Sprawdź PG_DB. Ćwiczenie oczekuje bazy furniture_dwh.")
    executable = shutil.which("dbt")
    require(executable, "Aktywuj .venv-dbt i sprawdź dbt --version.")
    env = {k:v for k,v in os.environ.items() if not k.startswith("DBT_")}
    env.update(LAB_PG_HOST=values["PG_HOST"], LAB_PG_PORT=values["PG_PORT"],
               LAB_PG_USER=values["PG_USER"], DBT_ENV_SECRET_LAB_PASSWORD=values["PG_PASSWORD"],
               DBT_SEND_ANONYMOUS_USAGE_STATS="false")
    base = "scd8_" + uuid4().hex[:12]
    with tempfile.TemporaryDirectory(prefix="scd8_") as tmp:
        folder = Path(tmp)
        write_project(folder, base, specs)
        dbt(executable, folder, env, "parse")
        verify_manifest(folder, base, specs)
        with closing(psycopg2.connect(host=values["PG_HOST"], port=int(values["PG_PORT"]),
                                    dbname=DB, user=values["PG_USER"], password=values["PG_PASSWORD"],
                                    connect_timeout=10)) as conn:
            exercise(conn, base, folder, env, executable, specs, args.step)
    LOG.info("PASS 7/7")


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO, format="%(message)s")
    try:
        main()
    except KeyboardInterrupt:
        LOG.warning("Przerwano ćwiczenie.")
        sys.exit(130)
    except Exception as exc:
        LOG.error("FAIL: %s", exc)
        sys.exit(1)
