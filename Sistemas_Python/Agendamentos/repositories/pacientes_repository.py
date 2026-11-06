import sqlite3

from repositories.base import connect_db, ensure_db_schema


def buscar_pacientes():
    ensure_db_schema()
    conn = connect_db()
    try:
        cursor = conn.cursor()
        cursor.execute(
            """
            SELECT id, nome, cpf, data_nascimento, telefone, email, endereco, cidade, observacoes_medicas, cep, numero, uf, data_cadastro
            FROM pacientes
            ORDER BY nome
            """
        )
        return cursor.fetchall()
    finally:
        conn.close()


def inserir_paciente(dados):
    ensure_db_schema()
    conn = connect_db()
    try:
        cursor = conn.cursor()
        cursor.execute(
            """
            INSERT INTO pacientes (
                nome, cpf, data_nascimento, telefone, email, endereco, cidade, observacoes_medicas, cep, numero, uf
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            dados,
        )
        conn.commit()
    finally:
        conn.close()


def atualizar_paciente(paciente_id, dados):
    ensure_db_schema()
    conn = connect_db()
    try:
        cursor = conn.cursor()
        cursor.execute(
            """
            UPDATE pacientes
            SET nome = ?, cpf = ?, data_nascimento = ?, telefone = ?, email = ?, endereco = ?, cidade = ?, observacoes_medicas = ?, cep = ?, numero = ?, uf = ?
            WHERE id = ?
            """,
            (*dados, paciente_id),
        )
        conn.commit()
    finally:
        conn.close()


def excluir_paciente(paciente_id):
    ensure_db_schema()
    conn = connect_db()
    try:
        cursor = conn.cursor()
        cursor.execute("DELETE FROM pacientes WHERE id = ?", (paciente_id,))
        conn.commit()
    finally:
        conn.close()
