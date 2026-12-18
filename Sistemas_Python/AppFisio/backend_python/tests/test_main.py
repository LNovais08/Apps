from fastapi.testclient import TestClient

from app import main
from app.main import create_app


def make_client(tmp_path, google_client_id: str | None = None) -> TestClient:
    return TestClient(
        create_app(tmp_path / "test.db", google_client_id=google_client_id)
    )


def test_root_and_health_check(tmp_path) -> None:
    client = make_client(tmp_path)

    assert client.get("/").json() == {"name": "AppFisio API", "status": "online"}
    assert client.get("/health").json() == {"status": "ok"}


def test_register_and_login_return_public_user_only(tmp_path) -> None:
    client = make_client(tmp_path)
    account = {
        "name": "Dra. Maria Silva",
        "email": "Maria@clinic.example",
        "crefito": "CREFITO 3/123456-F",
        "password": "senha-segura-123",
    }

    registration = client.post("/auth/register", json=account)
    login = client.post(
        "/auth/login",
        json={"email": "maria@clinic.example", "password": account["password"]},
    )

    assert registration.status_code == 201
    assert registration.json() == {
        "id": 1,
        "name": account["name"],
        "email": "maria@clinic.example",
        "crefito": account["crefito"],
    }
    assert login.status_code == 200
    assert login.json() == registration.json()
    assert "password" not in registration.json()


def test_duplicate_email_is_rejected_case_insensitively(tmp_path) -> None:
    client = make_client(tmp_path)
    account = {
        "name": "Maria Silva",
        "email": "maria@clinic.example",
        "crefito": "CREFITO 3/123456-F",
        "password": "senha-segura-123",
    }

    assert client.post("/auth/register", json=account).status_code == 201
    account["email"] = "MARIA@CLINIC.EXAMPLE"
    response = client.post("/auth/register", json=account)

    assert response.status_code == 409
    assert response.json()["detail"] == "Ja existe uma conta com este e-mail."


def test_invalid_credentials_are_rejected(tmp_path) -> None:
    client = make_client(tmp_path)
    response = client.post(
        "/auth/login",
        json={"email": "missing@clinic.example", "password": "wrong-password"},
    )

    assert response.status_code == 401
    assert response.json()["detail"] == "E-mail ou senha invalidos."


def test_password_reset_reports_missing_email_configuration(tmp_path) -> None:
    client = make_client(tmp_path)
    response = client.post(
        "/auth/password-reset",
        json={"email": "maria@clinic.example"},
    )

    assert response.status_code == 501
    assert "servico de e-mail" in response.json()["detail"]


def test_google_login_requires_oauth_configuration(tmp_path, monkeypatch) -> None:
    monkeypatch.delenv("GOOGLE_OAUTH_CLIENT_ID", raising=False)
    client = make_client(tmp_path)

    response = client.post("/auth/google", json={"id_token": "google-token"})

    assert response.status_code == 503
    assert "GOOGLE_OAUTH_CLIENT_ID" in response.json()["detail"]


def test_google_login_requires_crefito_then_creates_and_reuses_account(
    tmp_path, monkeypatch
) -> None:
    claims = {
        "sub": "google-user-123",
        "email": "maria@example.com",
        "email_verified": True,
        "name": "Maria Silva",
    }

    def verify(token, request, audience):
        assert token == "valid-google-token"
        assert audience == "web-client-id"
        return claims

    monkeypatch.setattr(main.google_id_token, "verify_oauth2_token", verify)
    client = make_client(tmp_path, google_client_id="web-client-id")

    needs_crefito = client.post(
        "/auth/google",
        json={"id_token": "valid-google-token"},
    )
    assert needs_crefito.status_code == 200
    assert needs_crefito.json() == {"requires_crefito": True, "user": None}

    created = client.post(
        "/auth/google",
        json={
            "id_token": "valid-google-token",
            "crefito": " CREFITO 3/123456-F ",
        },
    )
    assert created.status_code == 200
    assert created.json() == {
        "requires_crefito": False,
        "user": {
            "id": 1,
            "name": "Maria Silva",
            "email": "maria@example.com",
            "crefito": "CREFITO 3/123456-F",
        },
    }

    repeated = client.post(
        "/auth/google",
        json={"id_token": "valid-google-token"},
    )
    assert repeated.status_code == 200
    assert repeated.json() == created.json()


def test_google_login_rejects_unverified_email_and_bad_tokens(
    tmp_path, monkeypatch
) -> None:
    client = make_client(tmp_path, google_client_id="web-client-id")

    monkeypatch.setattr(
        main.google_id_token,
        "verify_oauth2_token",
        lambda token, request, audience: {
            "sub": "google-user-123",
            "email": "maria@example.com",
            "email_verified": False,
        },
    )
    unverified = client.post(
        "/auth/google",
        json={"id_token": "valid-token"},
    )
    assert unverified.status_code == 401

    def reject_token(token, request, audience):
        raise ValueError("invalid token")

    monkeypatch.setattr(
        main.google_id_token,
        "verify_oauth2_token",
        reject_token,
    )
    invalid = client.post("/auth/google", json={"id_token": "invalid-token"})
    assert invalid.status_code == 401


def test_google_login_links_verified_email_without_changing_password(
    tmp_path, monkeypatch
) -> None:
    client = make_client(tmp_path, google_client_id="web-client-id")
    account = {
        "name": "Maria Silva",
        "email": "maria@example.com",
        "crefito": "CREFITO 3/123456-F",
        "password": "senha-segura-123",
    }
    registration = client.post("/auth/register", json=account)
    monkeypatch.setattr(
        main.google_id_token,
        "verify_oauth2_token",
        lambda token, request, audience: {
            "sub": "google-user-456",
            "email": "maria@example.com",
            "email_verified": True,
            "name": "Maria Google",
        },
    )

    google_login = client.post(
        "/auth/google",
        json={"id_token": "verified-google-token"},
    )
    password_login = client.post(
        "/auth/login",
        json={"email": account["email"], "password": account["password"]},
    )

    assert google_login.status_code == 200
    assert google_login.json()["user"] == registration.json()
    assert password_login.status_code == 200
    assert password_login.json() == registration.json()
