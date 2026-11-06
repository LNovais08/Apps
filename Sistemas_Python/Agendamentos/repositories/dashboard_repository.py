from repositories.base import connect_db, ensure_db_schema


def contar_registros(tabela: str, campo: str = "id") -> int:
    ensure_db_schema()
    conn = connect_db()
    try:
        cursor = conn.cursor()
        cursor.execute(f"SELECT COUNT({campo}) FROM {tabela}")
        resultado = cursor.fetchone()[0]
        return resultado or 0
    finally:
        conn.close()


def contar_status(status: str) -> int:
    ensure_db_schema()
    conn = connect_db()
    try:
        cursor = conn.cursor()
        cursor.execute(
            "SELECT COUNT(*) FROM consultas WHERE UPPER(status) = ?",
            (status.upper(),),
        )
        resultado = cursor.fetchone()[0]
        return resultado or 0
    finally:
        conn.close()
