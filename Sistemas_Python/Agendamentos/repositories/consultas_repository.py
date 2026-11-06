import math
import sqlite3
from datetime import date

from repositories.base import connect_db, ensure_db_schema


def buscar_pacientes_agenda():
    ensure_db_schema()
    conn = connect_db()
    try:
        return conn.execute("SELECT id, nome FROM pacientes ORDER BY nome").fetchall()
    finally:
        conn.close()


def inserir_consulta(paciente_id, data_consulta, horario, valor, status="PENDENTE"):
    valor = float(valor)
    if not math.isfinite(valor) or valor < 0:
        raise ValueError("O valor da consulta deve ser um número não negativo.")

    ensure_db_schema()
    conn = connect_db()
    try:
        conn.execute(
            """
            INSERT INTO consultas (paciente_id, data_consulta, horario, valor, status)
            VALUES (?, ?, ?, ?, ?)
            """,
            (paciente_id, data_consulta, horario, valor, status),
        )
        conn.commit()
    finally:
        conn.close()


def atualizar_valor_consulta(consulta_id: int, valor: float) -> bool:
    valor = float(valor)
    if not math.isfinite(valor) or valor < 0:
        raise ValueError("O valor da consulta deve ser um número não negativo.")

    ensure_db_schema()
    conn = connect_db()
    try:
        cursor = conn.execute(
            "UPDATE consultas SET valor = ? WHERE id = ?",
            (valor, consulta_id),
        )
        conn.commit()
        return cursor.rowcount > 0
    finally:
        conn.close()


def buscar_consultas_do_mes(ano, mes):
    ensure_db_schema()
    conn = connect_db()
    try:
        return conn.execute(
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
    finally:
        conn.close()


def buscar_arrecadacao_por_dia(ano: int, mes: int):
    ensure_db_schema()
    conn = connect_db()
    try:
        return conn.execute(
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
    finally:
        conn.close()


def atualizar_status_consulta(consulta_id: int, status: str) -> bool:
    status_normalizado = status.strip().upper()
    status_permitidos = {"PENDENTE", "CONFIRMADA", "ATENDIDA", "CANCELADA"}
    if status_normalizado not in status_permitidos:
        raise ValueError(f"Status de consulta inválido: {status}")

    ensure_db_schema()
    conn = connect_db()
    try:
        cursor = conn.execute(
            "UPDATE consultas SET status = ? WHERE id = ?",
            (status_normalizado, consulta_id),
        )
        conn.commit()
        return cursor.rowcount > 0
    finally:
        conn.close()


def buscar_consultas_do_dia(data_consulta: str):
    ensure_db_schema()
    conn = connect_db()
    try:
        return conn.execute(
            """
            SELECT c.id, c.data_consulta, c.horario, c.status, p.nome
            FROM consultas c
            JOIN pacientes p ON p.id = c.paciente_id
            WHERE c.data_consulta = ? AND UPPER(c.status) != 'CANCELADA'
            ORDER BY c.horario
            """,
            (data_consulta,),
        ).fetchall()
    finally:
        conn.close()


def registrar_dispositivo(fcm_token: str, installation_id: str, nome: str | None = None):
    if not fcm_token.strip() or not installation_id.strip():
        raise ValueError("O token FCM e o identificador do dispositivo são obrigatórios.")

    ensure_db_schema()
    conn = connect_db()
    try:
        conn.execute(
            """
            UPDATE dispositivos
            SET installation_id = ?
            WHERE token = ?
              AND tipo_identificador = 'legacy_unknown'
              AND installation_id IS NULL
            """,
            (installation_id.strip(), installation_id.strip()),
        )
        conn.execute(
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
        conn.commit()
    finally:
        conn.close()


def buscar_dispositivos():
    ensure_db_schema()
    conn = connect_db()
    try:
        return conn.execute(
            "SELECT token FROM dispositivos WHERE tipo_identificador = 'fcm_token' ORDER BY id"
        ).fetchall()
    finally:
        conn.close()


def remover_dispositivo(fcm_token: str):
    ensure_db_schema()
    conn = connect_db()
    try:
        conn.execute(
            "DELETE FROM dispositivos WHERE token = ? AND tipo_identificador = 'fcm_token'",
            (fcm_token,),
        )
        conn.commit()
    finally:
        conn.close()


def notificacao_ja_enviada(consulta_id: int, fcm_token: str, data_envio: date):
    ensure_db_schema()
    conn = connect_db()
    try:
        return conn.execute(
            """
            SELECT 1 FROM notificacoes_enviadas
            WHERE consulta_id = ? AND token = ? AND data_envio = ?
            """,
            (consulta_id, fcm_token, data_envio.isoformat()),
        ).fetchone() is not None
    finally:
        conn.close()


def marcar_notificacao_enviada(consulta_id: int, fcm_token: str, data_envio: date):
    ensure_db_schema()
    conn = connect_db()
    try:
        conn.execute(
            """
            INSERT OR IGNORE INTO notificacoes_enviadas (consulta_id, token, data_envio)
            VALUES (?, ?, ?)
            """,
            (consulta_id, fcm_token, data_envio.isoformat()),
        )
        conn.commit()
    finally:
        conn.close()
