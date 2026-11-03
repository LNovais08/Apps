import sqlite3
from unittest.mock import patch

import pytest
from fastapi import HTTPException

import api
import database


def test_admin_endpoint_rejects_missing_bearer_token():
    with pytest.raises(HTTPException) as erro:
        api.exigir_administradora(None)

    assert erro.value.status_code == 401


def test_admin_endpoint_rejects_accounts_without_admin_role():
    with (
        patch.object(api, "_firebase_app", return_value=object()),
        patch.object(
            api.auth,
            "verify_id_token",
            return_value={"uid": "user-1", "role": "employee"},
        ),
    ):
        with pytest.raises(HTTPException) as erro:
            api.exigir_administradora("Bearer valid-token")

    assert erro.value.status_code == 403


def test_admin_endpoint_accepts_admin_role_and_checks_revocation():
    claims = {"uid": "admin-1", "email": "admin@example.com", "role": "admin"}
    with (
        patch.object(api, "_firebase_app", return_value=object()),
        patch.object(api.auth, "verify_id_token", return_value=claims) as verificar,
    ):
        resultado = api.exigir_administradora("Bearer valid-token")

    assert resultado == claims
    verificar.assert_called_once_with(
        "valid-token",
        app=verificar.call_args.kwargs["app"],
        check_revoked=True,
    )


def test_auth_me_route_requires_admin_and_returns_verified_identity():
    claims = {
        "uid": "admin-1",
        "email": "admin@example.com",
        "role": "admin",
    }
    assert api.consultar_sessao(claims) == claims


def test_invalid_firebase_token_is_unauthorized():
    with (
        patch.object(api, "_firebase_app", return_value=object()),
        patch.object(
            api.auth,
            "verify_id_token",
            side_effect=api.auth.InvalidIdTokenError("invalid"),
        ),
    ):
        with pytest.raises(HTTPException) as erro:
            api.exigir_administradora("Bearer invalid-token")

    assert erro.value.status_code == 401


def test_manual_notification_endpoint_requires_admin_role():
    rota = next(
        rota for rota in api.app.routes
        if getattr(rota, "path", None) == "/notifications/send-today"
    )

    assert any(
        dependencia.dependency is api.exigir_administradora
        for dependencia in rota.dependencies
    )


def test_device_endpoint_still_accepts_anonymous_firebase_sessions():
    with (
        patch.object(api, "_firebase_app", return_value=object()),
        patch.object(
            api.auth,
            "verify_id_token",
            return_value={"firebase": {"sign_in_provider": "anonymous"}},
        ),
    ):
        api.validar_dispositivo(
            x_api_key=None,
            authorization="Bearer anonymous-token",
        )


def test_device_endpoint_persists_fcm_token_and_replaces_rotated_token(
    tmp_path,
    monkeypatch,
):
    database_path = tmp_path / "clinic.db"
    monkeypatch.setattr(database, "DB_PATH", database_path)

    with (
        patch.object(api, "_firebase_app", return_value=object()),
        patch.object(
            api.auth,
            "verify_id_token",
            return_value={"firebase": {"sign_in_provider": "anonymous"}},
        ),
    ):
        api.validar_dispositivo(
            x_api_key=None,
            authorization="Bearer anonymous-token",
        )
        for token in (
            "fcm-registration-token-version-one",
            "fcm-registration-token-version-two",
        ):
            response = api.registrar_dispositivo_mobile(
                api.DispositivoInput(
                    fid="installation-12345",
                    fcm_token=token,
                )
            )
            assert response == {"registrado": True}

    assert database.buscar_dispositivos() == [
        ("fcm-registration-token-version-two",)
    ]
    with sqlite3.connect(database_path) as connection:
        assert connection.execute("SELECT COUNT(*) FROM dispositivos").fetchone()[0] == 1
