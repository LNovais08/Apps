import sqlite3
from datetime import date
from unittest.mock import patch

import database
import notification_service
from firebase_admin import messaging


def test_legacy_fid_is_upgraded_in_place_to_a_rotatable_fcm_token(
    tmp_path,
    monkeypatch,
):
    database_path = tmp_path / "legacy.db"
    installation_id = "legacy-installation-12345"
    with sqlite3.connect(database_path) as connection:
        connection.execute(
            """
            CREATE TABLE dispositivos (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                token TEXT NOT NULL UNIQUE,
                nome TEXT,
                atualizado_em TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
                tipo_identificador TEXT NOT NULL DEFAULT 'fcm_token'
            )
            """
        )
        connection.execute(
            """
            INSERT INTO dispositivos (token, tipo_identificador)
            VALUES (?, 'firebase_installation_id')
            """,
            (installation_id,),
        )

    database.ensure_schema(database_path)
    monkeypatch.setattr(database, "DB_PATH", database_path)
    assert database.buscar_dispositivos() == []
    database.registrar_dispositivo(
        "rotated-fcm-token-123456789",
        installation_id,
    )

    assert database.buscar_dispositivos() == [("rotated-fcm-token-123456789",)]
    with sqlite3.connect(database_path) as connection:
        row = connection.execute(
            "SELECT token, tipo_identificador, installation_id FROM dispositivos"
        ).fetchone()
    assert row == (
        "rotated-fcm-token-123456789",
        "fcm_token",
        installation_id,
    )


def test_legacy_record_without_identifier_type_is_upgraded_on_device_registration(
    tmp_path,
    monkeypatch,
):
    database_path = tmp_path / "unknown-legacy.db"
    installation_id = "older-installation-12345"
    with sqlite3.connect(database_path) as connection:
        connection.execute(
            """
            CREATE TABLE dispositivos (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                token TEXT NOT NULL UNIQUE,
                nome TEXT,
                atualizado_em TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
            )
            """
        )
        connection.execute(
            "INSERT INTO dispositivos (token) VALUES (?)",
            (installation_id,),
        )

    database.ensure_schema(database_path)
    monkeypatch.setattr(database, "DB_PATH", database_path)
    assert database.buscar_dispositivos() == []
    database.registrar_dispositivo(
        "fresh-fcm-token-123456789",
        installation_id,
    )

    assert database.buscar_dispositivos() == [("fresh-fcm-token-123456789",)]
    with sqlite3.connect(database_path) as connection:
        assert connection.execute(
            "SELECT COUNT(*) FROM dispositivos"
        ).fetchone()[0] == 1


def test_sender_uses_fcm_tokens_and_deduplicates_successful_sends(
    tmp_path,
    monkeypatch,
):
    database_path = tmp_path / "notifications.db"
    monkeypatch.setattr(database, "DB_PATH", database_path)
    database.ensure_schema()
    with sqlite3.connect(database_path) as connection:
        cursor = connection.execute(
            """
            INSERT INTO pacientes (
                nome, cpf, data_nascimento, telefone, endereco, cidade,
                observacoes_medicas, cep, numero, uf
            ) VALUES ('Teste', '000', '2000-01-01', '000', '', '', '', '', '', '')
            """
        )
        patient_id = cursor.lastrowid
    appointment_date = date(2026, 11, 3)
    database.inserir_consulta(patient_id, appointment_date.isoformat(), "09:30", 100)
    database.registrar_dispositivo(
        "fcm-token-for-this-device-123",
        "installation-12345",
    )

    with (
        patch.object(notification_service, "_firebase_app", return_value=object()),
        patch.object(notification_service.messaging, "send") as send,
    ):
        first_result = notification_service.enviar_notificacoes_do_dia(
            appointment_date
        )
        second_result = notification_service.enviar_notificacoes_do_dia(
            appointment_date
        )

    assert first_result["enviadas"] == 1
    assert first_result["falhas"] == 0
    assert second_result["ignoradas"] == 1
    assert send.call_count == 1
    message = send.call_args.args[0]
    assert message.token == "fcm-token-for-this-device-123"
    assert message.data == {
        "consulta_id": "1",
        "data_consulta": appointment_date.isoformat(),
    }


def test_invalid_fcm_token_is_removed_after_firebase_rejects_it(
    tmp_path,
    monkeypatch,
):
    database_path = tmp_path / "invalid-token.db"
    monkeypatch.setattr(database, "DB_PATH", database_path)
    database.ensure_schema()
    with sqlite3.connect(database_path) as connection:
        cursor = connection.execute(
            """
            INSERT INTO pacientes (
                nome, cpf, data_nascimento, telefone, endereco, cidade,
                observacoes_medicas, cep, numero, uf
            ) VALUES ('Teste', '000', '2000-01-01', '000', '', '', '', '', '', '')
            """
        )
        patient_id = cursor.lastrowid
    appointment_date = date(2026, 11, 3)
    database.inserir_consulta(patient_id, appointment_date.isoformat(), "09:30", 100)
    database.registrar_dispositivo(
        "invalid-fcm-token-for-this-device",
        "installation-12345",
    )

    with (
        patch.object(notification_service, "_firebase_app", return_value=object()),
        patch.object(
            notification_service.messaging,
            "send",
            side_effect=messaging.UnregisteredError("token no longer exists"),
        ),
    ):
        result = notification_service.enviar_notificacoes_do_dia(appointment_date)

    assert result["falhas"] == 1
    assert database.buscar_dispositivos() == []
