import base64
import logging
import secrets
from pathlib import Path


# ============================================================
# PROJECT CONFIGURATION
# ============================================================

ROOT = Path(__file__).resolve().parents[1]
ENV_FILE = ROOT / ".env.airflow"


# ============================================================
# AIRFLOW ENVIRONMENT INITIALIZATION
# ============================================================

def main() -> None:

    logging.basicConfig(
        level=logging.INFO,
        format="%(levelname)s %(message)s"
    )

    values = {
        "AF_DB_PASSWORD": secrets.token_hex(24),

        "AF_ADMIN_PASSWORD": secrets.token_hex(16),

        "AF_FERNET_KEY": base64.urlsafe_b64encode(
            secrets.token_bytes(32)
        ).decode("ascii"),

        "AF_JWT_SECRET": secrets.token_hex(64),

        "AF_API_SECRET": secrets.token_hex(32),
    }

    try:
        with ENV_FILE.open("x", encoding="ascii") as output:

            for key, value in values.items():
                output.write(f"{key}={value}\n")

    except FileExistsError:

        logging.info(
            "Plik .env.airflow już istnieje. "
            "Zachowano jego zawartość."
        )

        return

    logging.info(
        "Utworzono .env.airflow w katalogu projektu."
    )


# ============================================================
# ENTRY POINT
# ============================================================

if __name__ == "__main__":
    main()