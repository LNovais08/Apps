import math
import sqlite3
from contextlib import closing
from pathlib import Path
from datetime import date

BASE_DIR = Path(__file__).resolve().parent
DB_PATH = BASE_DIR / "db" / "clinica.db"
DB_PATH.parent.mkdir(parents=True, exist_ok=True)


def buscar_pacientes_agenda():
    ensure_schema()
    with closing(sqlite3.connect(_get_db_path())) as conexao, conexao:
        return conexao.execute("SELECT id, nome FROM pacientes ORDER BY nome").fetchall()


def inserir_consulta(paciente_id, data_consulta, horario, valor, status="PENDENTE"):
    valor = float(valor)
    if not math.isfinite(valor) or valor < 0:
        raise ValueError("O valor da consulta deve ser um número não negativo.")

    ensure_schema()
    with closing(sqlite3.connect(_get_db_path())) as conexao, conexao:
        conexao.execute(
            """
            INSERT INTO consultas (paciente_id, data_consulta, horario, valor, status)
            VALUES (?, ?, ?, ?, ?)
            """,
            (paciente_id, data_consulta, horario, valor, status),
        )


def atualizar_valor_consulta(consulta_id: int, valor: float) -> bool:
    valor = float(valor)
    if not math.isfinite(valor) or valor < 0:
        raise ValueError("O valor da consulta deve ser um número não negativo.")

    ensure_schema()
    with closing(sqlite3.connect(_get_db_path())) as conexao, conexao:
        cursor = conexao.execute(
            "UPDATE consultas SET valor = ? WHERE id = ?",
            (valor, consulta_id),
        )
        return cursor.rowcount > 0


def buscar_consultas_do_mes(ano, mes):
    ensure_schema()
    with closing(sqlite3.connect(_get_db_path())) as conexao, conexao:
        return conexao.execute(
            """
        SELECT c.data_consulta, c.horario, c.status, p.nome, c.id, c.valor
        FROM consultas c
        JOIN pacientes p ON p.id = c.paciente_id
        WHERE strftime('%Y', c.data_consulta) = ?
          AND strftime('%m', c.data_consulta) = ?
        ORDER BY c.data_consulta, c.horario
        """,
            (str(ano), f"{mes:02d}"),
        ).fetchall()


def buscar_arrecadacao_por_dia(ano: int, mes: int):
    ensure_schema()
    with closing(sqlite3.connect(_get_db_path())) as conexao, conexao:
        return conexao.execute(
            """
            SELECT
                data_consulta,
                COALESCE(SUM(valor), 0),
                COUNT(*),
                COUNT(valor)
            FROM consultas
            WHERE strftime('%Y', data_consulta) = ?
              AND strftime('%m', data_consulta) = ?
            GROUP BY data_consulta
            ORDER BY data_consulta
            """,
            (str(ano), f"{mes:02d}"),
        ).fetchall()


def atualizar_status_consulta(consulta_id: int, status: str) -> bool:
    status_normalizado = status.strip().upper()
    status_permitidos = {"PENDENTE", "CONFIRMADA", "ATENDIDA", "CANCELADA"}
    if status_normalizado not in status_permitidos:
        raise ValueError(f"Status de consulta inválido: {status}")

    ensure_schema()
    with closing(sqlite3.connect(_get_db_path())) as conexao, conexao:
        cursor = conexao.execute(
            "UPDATE consultas SET status = ? WHERE id = ?",
            (status_normalizado, consulta_id),
        )
        return cursor.rowcount > 0


def buscar_consultas_do_dia(data_consulta: str):
    """Retorna consultas ativas do dia, incluindo o ID para deduplicar envios."""
    ensure_schema()
    with closing(sqlite3.connect(_get_db_path())) as conexao, conexao:
        return conexao.execute(
            """
            SELECT c.id, c.data_consulta, c.horario, c.status, p.nome
            FROM consultas c
            JOIN pacientes p ON p.id = c.paciente_id
            WHERE c.data_consulta = ? AND UPPER(c.status) != 'CANCELADA'
            ORDER BY c.horario
            """,
            (data_consulta,),
        ).fetchall()


def registrar_dispositivo(
    fcm_token: str,
    installation_id: str,
    nome: str | None = None,
):
    if not fcm_token.strip() or not installation_id.strip():
        raise ValueError("O token FCM e o identificador do dispositivo são obrigatórios.")

    ensure_schema()
    with closing(sqlite3.connect(_get_db_path())) as conexao, conexao:
        conexao.execute(
            """
            UPDATE dispositivos
            SET installation_id = ?
            WHERE token = ?
              AND tipo_identificador = 'legacy_unknown'
              AND installation_id IS NULL
            """,
            (installation_id.strip(), installation_id.strip()),
        )
        conexao.execute(
            """
            INSERT INTO dispositivos (
                token, nome, atualizado_em, tipo_identificador, installation_id
            )
            VALUES (?, ?, CURRENT_TIMESTAMP, 'fcm_token', ?)
            ON CONFLICT(installation_id) WHERE installation_id IS NOT NULL DO UPDATE SET
                token = excluded.token,
                nome = excluded.nome,
                tipo_identificador = 'fcm_token',
                atualizado_em = CURRENT_TIMESTAMP
            """,
            (fcm_token.strip(), nome, installation_id.strip()),
        )


def buscar_dispositivos():
    ensure_schema()
    with closing(sqlite3.connect(_get_db_path())) as conexao, conexao:
        return conexao.execute(
            "SELECT token FROM dispositivos WHERE tipo_identificador = 'fcm_token' ORDER BY id"
        ).fetchall()


def remover_dispositivo(fcm_token: str):
    ensure_schema()
    with closing(sqlite3.connect(_get_db_path())) as conexao, conexao:
        conexao.execute(
            "DELETE FROM dispositivos WHERE token = ? AND tipo_identificador = 'fcm_token'",
            (fcm_token,),
        )


def notificacao_ja_enviada(consulta_id: int, fcm_token: str, data_envio: date):
    ensure_schema()
    with sqlite3.connect(_get_db_path()) as conexao:
        return conexao.execute(
            """
            SELECT 1 FROM notificacoes_enviadas
            WHERE consulta_id = ? AND token = ? AND data_envio = ?
            """,
            (consulta_id, fcm_token, data_envio.isoformat()),
        ).fetchone() is not None


def marcar_notificacao_enviada(consulta_id: int, fcm_token: str, data_envio: date):
    ensure_schema()
    with sqlite3.connect(_get_db_path()) as conexao:
        conexao.execute(
            """
            INSERT OR IGNORE INTO notificacoes_enviadas (consulta_id, token, data_envio)
            VALUES (?, ?, ?)
            """,
            (consulta_id, fcm_token, data_envio.isoformat()),
        )


def _get_db_path() -> Path:
    return DB_PATH


def ensure_schema(db_path: Path | None = None):
    caminho_db = Path(db_path) if db_path is not None else DB_PATH
    caminho_db.parent.mkdir(parents=True, exist_ok=True)
    with closing(sqlite3.connect(caminho_db)) as conexao, conexao:
        cursor = conexao.cursor()
        cursor.execute(
            """
            CREATE TABLE IF NOT EXISTS pacientes (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                nome TEXT NOT NULL,
                cpf TEXT NOT NULL,
                data_nascimento TEXT NOT NULL,
                telefone TEXT NOT NULL,
                email TEXT,
                endereco TEXT NOT NULL,
                cidade TEXT NOT NULL,
                observacoes_medicas TEXT NOT NULL,
                cep TEXT NOT NULL,
                numero TEXT NOT NULL,
                uf TEXT NOT NULL,
                data_cadastro TEXT DEFAULT CURRENT_TIMESTAMP
            )
            """
        )
        colunas = [coluna[1] for coluna in cursor.execute("PRAGMA table_info(pacientes)")]
        if "email" not in colunas:
            cursor.execute("ALTER TABLE pacientes ADD COLUMN email TEXT")

        cursor.execute(
            """
            CREATE TABLE IF NOT EXISTS consultas (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                paciente_id INTEGER NOT NULL,
                data_consulta TEXT NOT NULL,
                horario TEXT NOT NULL,
                valor REAL,
                status TEXT NOT NULL DEFAULT 'PENDENTE',
                FOREIGN KEY (paciente_id) REFERENCES pacientes(id)
            )
            """
        )
        colunas_consultas = [
            coluna[1] for coluna in cursor.execute("PRAGMA table_info(consultas)")
        ]
        if "valor" not in colunas_consultas:
            cursor.execute("ALTER TABLE consultas ADD COLUMN valor REAL")
        cursor.execute(
            """
            CREATE TABLE IF NOT EXISTS dispositivos (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                token TEXT NOT NULL UNIQUE,
                nome TEXT,
                atualizado_em TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
                tipo_identificador TEXT NOT NULL DEFAULT 'fcm_token',
                installation_id TEXT
            )
            """
        )
        colunas_dispositivos = [
            coluna[1] for coluna in cursor.execute("PRAGMA table_info(dispositivos)")
        ]
        if "tipo_identificador" not in colunas_dispositivos:
            cursor.execute(
                "ALTER TABLE dispositivos ADD COLUMN tipo_identificador TEXT NOT NULL DEFAULT 'legacy_unknown'"
            )
        if "installation_id" not in colunas_dispositivos:
            cursor.execute("ALTER TABLE dispositivos ADD COLUMN installation_id TEXT")
        cursor.execute(
            """
            UPDATE dispositivos
            SET installation_id = token
            WHERE tipo_identificador = 'firebase_installation_id'
              AND installation_id IS NULL
            """
        )
        cursor.execute(
            """
            CREATE UNIQUE INDEX IF NOT EXISTS idx_dispositivos_installation_id
            ON dispositivos (installation_id)
            WHERE installation_id IS NOT NULL
            """
        )
        cursor.execute(
            """
            CREATE TABLE IF NOT EXISTS notificacoes_enviadas (
                consulta_id INTEGER NOT NULL,
                token TEXT NOT NULL,
                data_envio TEXT NOT NULL,
                PRIMARY KEY (consulta_id, token, data_envio)
            )
            """
        )


if __name__ == "__main__":
    ensure_schema()
    print("Banco criado com sucesso!")