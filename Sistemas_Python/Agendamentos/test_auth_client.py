from unittest.mock import patch

import pytest

import auth_client
from auth_client import FirebaseAuthClient, FirebaseAuthError, _api_endpoint


class Resposta:
    def __init__(self, payload, status_code=200):
        self._payload = payload
        self.status_code = status_code
        self.ok = status_code < 400

    def json(self):
        return self._payload


def test_api_endpoint_requires_https_outside_localhost():
    assert _api_endpoint("https://api.example.com/", "/auth/me") == (
        "https://api.example.com/auth/me"
    )
    assert _api_endpoint("http://localhost:8000", "/auth/me") == (
        "http://localhost:8000/auth/me"
    )
    with pytest.raises(FirebaseAuthError):
        _api_endpoint("http://api.example.com", "/auth/me")


def test_api_base_url_comes_from_trusted_runtime_configuration():
    cliente = FirebaseAuthClient()
    with patch.dict("os.environ", {"MEU_CONSULTORIO_API_URL": "https://api.example.com/"}):
        assert cliente.api_base_url() == "https://api.example.com"


def test_api_base_url_must_be_configured_before_login():
    cliente = FirebaseAuthClient()
    with patch.object(auth_client, "files") as recursos:
        recursos.return_value.joinpath.return_value.read_text.return_value = (
            '{"api_base_url": ""}'
        )
        with (
            patch.dict("os.environ", {"MEU_CONSULTORIO_API_URL": ""}),
            pytest.raises(FirebaseAuthError, match="Configure a URL HTTPS"),
        ):
            cliente.api_base_url()


def test_firebase_client_key_is_read_from_bundled_android_configuration():
    assert FirebaseAuthClient()._firebase_api_key().startswith("AIza")


def test_sign_in_keeps_tokens_only_in_client_memory():
    cliente = FirebaseAuthClient()
    resposta = Resposta(
        {"idToken": "id-token", "refreshToken": "refresh-token", "expiresIn": "3600"}
    )
    with (
        patch.object(cliente, "_firebase_api_key", return_value="public-key"),
        patch("auth_client.requests.post", return_value=resposta) as postar,
    ):
        cliente.sign_in("admin@example.com", "password")
        token = cliente.id_token()

    assert token == "id-token"
    assert cliente._refresh_token == "refresh-token"
    assert "password" not in repr(cliente.__dict__)
    assert postar.call_args.kwargs["json"]["returnSecureToken"] is True


def test_sign_in_reports_invalid_credentials_without_leaking_provider_details():
    cliente = FirebaseAuthClient()
    resposta = Resposta(
        {"error": {"message": "INVALID_LOGIN_CREDENTIALS"}}, status_code=400
    )
    with (
        patch.object(cliente, "_firebase_api_key", return_value="public-key"),
        patch("auth_client.requests.post", return_value=resposta),
        pytest.raises(FirebaseAuthError, match="E-mail ou senha incorretos"),
    ):
        cliente.sign_in("admin@example.com", "wrong-password")


def test_refresh_rotates_tokens_when_id_token_is_expiring():
    cliente = FirebaseAuthClient()
    cliente._id_token = "old-id-token"
    cliente._refresh_token = "old-refresh-token"
    cliente._expires_at = 0
    resposta = Resposta(
        {
            "id_token": "new-id-token",
            "refresh_token": "new-refresh-token",
            "expires_in": "3600",
        }
    )
    with (
        patch.object(cliente, "_firebase_api_key", return_value="public-key"),
        patch("auth_client.requests.post", return_value=resposta) as postar,
    ):
        token = cliente.id_token()

    assert token == "new-id-token"
    assert cliente._refresh_token == "new-refresh-token"
    assert postar.call_args.kwargs["data"]["refresh_token"] == "old-refresh-token"
    assert postar.call_args.args[0].startswith(
        "https://securetoken.googleapis.com/v1/token"
    )


def test_sign_out_clears_session_even_when_server_revocation_fails():
    cliente = FirebaseAuthClient()
    cliente._id_token = "id-token"
    cliente._refresh_token = "refresh-token"
    cliente._expires_at = 0
    resposta = Resposta({"detail": "unavailable"}, status_code=503)
    with (
        patch.object(cliente, "_firebase_api_key", return_value="public-key"),
        patch("auth_client.requests.post", return_value=resposta),
        pytest.raises(FirebaseAuthError, match="encerrada neste dispositivo"),
    ):
        cliente.sign_out("https://api.example.com")

    assert cliente._id_token is None
    assert cliente._refresh_token is None
