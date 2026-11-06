import math
import sqlite3
from contextlib import closing
from datetime import date
from pathlib import Path

from repositories.consultas_repository import (
    atualizar_status_consulta as atualizar_status_consulta_repo,
    atualizar_valor_consulta as atualizar_valor_consulta_repo,
    buscar_arrecadacao_por_dia as buscar_arrecadacao_por_dia_repo,
    buscar_consultas_do_dia as buscar_consultas_do_dia_repo,
    buscar_consultas_do_mes as buscar_consultas_do_mes_repo,
    buscar_dispositivos as buscar_dispositivos_repo,
    buscar_pacientes_agenda as buscar_pacientes_agenda_repo,
    inserir_consulta as inserir_consulta_repo,
    marcar_notificacao_enviada as marcar_notificacao_enviada_repo,
    notificacao_ja_enviada as notificacao_ja_enviada_repo,
    registrar_dispositivo as registrar_dispositivo_repo,
    remover_dispositivo as remover_dispositivo_repo,
)

BASE_DIR = Path(__file__).resolve().parent
DB_PATH = BASE_DIR / "db" / "clinica.db"
DB_PATH.parent.mkdir(parents=True, exist_ok=True)


def buscar_pacientes_agenda():
    return buscar_pacientes_agenda_repo()


def inserir_consulta(paciente_id, data_consulta, horario, valor, status="PENDENTE"):
    return inserir_consulta_repo(paciente_id, data_consulta, horario, valor, status)


def atualizar_valor_consulta(consulta_id: int, valor: float) -> bool:
    return atualizar_valor_consulta_repo(consulta_id, valor)


def buscar_consultas_do_mes(ano, mes):
    return buscar_consultas_do_mes_repo(ano, mes)


def buscar_arrecadacao_por_dia(ano: int, mes: int):
    return buscar_arrecadacao_por_dia_repo(ano, mes)


def atualizar_status_consulta(consulta_id: int, status: str) -> bool:
    return atualizar_status_consulta_repo(consulta_id, status)


def buscar_consultas_do_dia(data_consulta: str):
    """Retorna consultas ativas do dia, incluindo o ID para deduplicar envios."""
    return buscar_consultas_do_dia_repo(data_consulta)


def registrar_dispositivo(
    fcm_token: str,
    installation_id: str,
    nome: str | None = None,
):
    return registrar_dispositivo_repo(fcm_token, installation_id, nome)


def buscar_dispositivos():
    return buscar_dispositivos_repo()


def remover_dispositivo(fcm_token: str):
    return remover_dispositivo_repo(fcm_token)


def notificacao_ja_enviada(consulta_id: int, fcm_token: str, data_envio: date):
    return notificacao_ja_enviada_repo(consulta_id, fcm_token, data_envio)


def marcar_notificacao_enviada(consulta_id: int, fcm_token: str, data_envio: date):
    return marcar_notificacao_enviada_repo(consulta_id, fcm_token, data_envio)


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