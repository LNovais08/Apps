import sqlite3

import pytest
from fastapi.testclient import TestClient

from app import sessions
from app.main import create_app

PATIENT = {
    "client_request_id": "request-0001",
    "name": "Paciente Fictício",
    "specialty": "Fisioterapia Ortopédica",
    "phone": "(00) 00000-0000",
    "email": "ficticio@example.com",
    "birth_date": "1990-01-31",
    "address": "Rua Inventada, 1",
    "notes": "Anamnese de teste.",
    "avatar_color": 0xFF6A4A9C,
}


def make_client(tmp_path) -> TestClient:
    return TestClient(create_app(tmp_path / "test.db", google_client_id=""))


def sign_up(client: TestClient, email: str = "fisio@example.com") -> dict[str, str]:
    response = client.post(
        "/auth/register",
        json={
            "name": "Profissional Teste",
            "email": email,
            "crefito": "CREFITO 0/000000-F",
            "password": "senha-segura-123",
        },
    )
    return {"Authorization": f"Bearer {response.headers['X-Session-Token']}"}


def test_create_read_update_and_archive_patient(tmp_path) -> None:
    client = make_client(tmp_path)
    auth = sign_up(client)

    created = client.post("/patients", json=PATIENT, headers=auth)
    assert created.status_code == 201
    patient = created.json()
    url = f"/patients/{patient['id']}"
    assert patient["notes"] == "Anamnese de teste."
    assert created.headers["Cache-Control"] == "no-store"

    listed = client.get("/patients", headers=auth).json()
    assert [item["id"] for item in listed] == [patient["id"]]
    assert "notes" not in listed[0] and "address" not in listed[0]
    assert client.get(url, headers=auth).json() == patient

    updated = client.patch(
        url, json={"name": "Nome Alterado", "phone": None}, headers=auth
    )
    assert updated.status_code == 200
    assert updated.json() == {**patient, "name": "Nome Alterado", "phone": None}

    assert client.delete(url, headers=auth).status_code == 204
    assert client.delete(url, headers=auth).status_code == 204
    assert client.get("/patients", headers=auth).json() == []
    archived = client.get("/patients?archived=true", headers=auth).json()
    assert [item["id"] for item in archived] == [patient["id"]]
    assert client.get(url, headers=auth).json() == {
        **updated.json(),
        "archived": True,
    }
    assert client.patch(url, json={"name": "Z"}, headers=auth).status_code == 409

    restored = client.post(f"{url}/restore", headers=auth)
    assert restored.json() == updated.json()
    assert client.get("/patients?archived=true", headers=auth).json() == []
    assert client.delete("/patients/unknown", headers=auth).status_code == 404


def test_repeated_submission_does_not_duplicate_patient(tmp_path) -> None:
    client = make_client(tmp_path)
    auth = sign_up(client)

    first = client.post("/patients", json=PATIENT, headers=auth)
    retry = client.post(
        "/patients", json={**PATIENT, "name": "Nome Corrigido"}, headers=auth
    )

    assert retry.status_code == 200
    assert retry.json()["id"] == first.json()["id"]
    assert retry.json()["name"] == "Nome Corrigido"
    assert len(client.get("/patients", headers=auth).json()) == 1


@pytest.mark.parametrize(
    "change",
    [
        {"name": "   "},
        {"specialty": None},
        {"email": "invalido"},
        {"birth_date": "2999-01-01"},
        {"notes": "x" * 10_001},
        {"avatar_color": -1},
        {"owner_user_id": 99},
    ],
)
def test_invalid_patient_data_is_rejected(tmp_path, change) -> None:
    client = make_client(tmp_path)
    auth = sign_up(client)

    assert (
        client.post("/patients", json={**PATIENT, **change}, headers=auth).status_code
        == 422
    )
    patient = client.post("/patients", json=PATIENT, headers=auth).json()
    url = f"/patients/{patient['id']}"
    assert client.patch(url, json=change, headers=auth).status_code == 422
    assert client.get(url, headers=auth).json() == patient


def test_patient_routes_require_a_valid_session(tmp_path, monkeypatch) -> None:
    client = make_client(tmp_path)
    auth = sign_up(client)
    requests = [
        ("GET", "/patients"),
        ("GET", "/patients/any-id"),
        ("POST", "/patients"),
        ("PATCH", "/patients/any-id"),
        ("DELETE", "/patients/any-id"),
        ("POST", "/patients/any-id/restore"),
        ("GET", "/sessions"),
        ("POST", "/sessions"),
        ("PATCH", "/sessions/any-id"),
    ]

    for method, url in requests:
        for headers in ({}, {"Authorization": "Bearer invalid"}):
            response = client.request(method, url, json=PATIENT, headers=headers)
            assert response.status_code == 401, (method, url)

    assert client.post("/auth/logout", headers=auth).status_code == 204
    assert client.get("/patients", headers=auth).status_code == 401

    monkeypatch.setattr(sessions, "SESSION_LIFETIME_SECONDS", -1)
    expired = sign_up(client, "outro@example.com")
    assert client.get("/patients", headers=expired).status_code == 401


def test_professionals_cannot_access_each_other_patients(tmp_path) -> None:
    client = make_client(tmp_path)
    owner = sign_up(client)
    other = sign_up(client, "outro@example.com")
    patient = client.post("/patients", json=PATIENT, headers=owner).json()
    url = f"/patients/{patient['id']}"

    assert client.get("/patients", headers=other).json() == []
    assert client.get(url, headers=other).status_code == 404
    assert client.patch(url, json={"name": "X"}, headers=other).status_code == 404
    assert client.delete(url, headers=other).status_code == 404
    assert client.get(url, headers=owner).json() == patient


def test_patients_persist_after_api_restart(tmp_path) -> None:
    client = make_client(tmp_path)
    patient = client.post("/patients", json=PATIENT, headers=sign_up(client)).json()

    restarted = make_client(tmp_path)
    login = restarted.post(
        "/auth/login",
        json={"email": "fisio@example.com", "password": "senha-segura-123"},
    )
    auth = {"Authorization": f"Bearer {login.headers['X-Session-Token']}"}

    assert restarted.get(f"/patients/{patient['id']}", headers=auth).json() == patient


def test_only_token_hashes_are_stored(tmp_path) -> None:
    auth = sign_up(make_client(tmp_path))
    token = auth["Authorization"].removeprefix("Bearer ")

    with sqlite3.connect(tmp_path / "test.db") as connection:
        stored = connection.execute("SELECT token_hash FROM sessions").fetchone()[0]
    connection.close()

    assert stored != token


def test_browser_can_send_authorization_and_read_session_header(tmp_path) -> None:
    client = make_client(tmp_path)
    origin = {"Origin": "http://127.0.0.1:8080"}

    preflight = client.options(
        "/patients/any-id",
        headers={
            **origin,
            "Access-Control-Request-Method": "PATCH",
            "Access-Control-Request-Headers": "Authorization,Content-Type",
        },
    )
    health = client.get("/health", headers=origin)

    assert preflight.status_code == 200
    assert "X-Session-Token" in health.headers["Access-Control-Expose-Headers"]
