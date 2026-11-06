from pathlib import Path
import sqlite3

BASE_DIR = Path(__file__).resolve().parent.parent
DB_PATH = BASE_DIR / "db" / "clinica.db"


def get_db_path() -> Path:
    try:
        import database as database_module

        current_path = getattr(database_module, "DB_PATH", None)
        if current_path is not None:
            return Path(current_path)
    except Exception:
        pass
    return DB_PATH


def connect_db() -> sqlite3.Connection:
    return sqlite3.connect(get_db_path())


def ensure_db_schema() -> None:
    from database import ensure_schema

    ensure_schema(get_db_path())
