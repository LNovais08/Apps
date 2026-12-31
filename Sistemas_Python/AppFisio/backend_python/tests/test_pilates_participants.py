from fastapi.testclient import TestClient

from app.main import create_app


PARTICIPANT = {
    "client_request_id": "pilates-test-1",
    "name": "Pessoa Fictícia",
    "email": "ficticio@example.com",
    "phone": "(00) 00000-0000",
    "class_name": "",
    "plan": "Avulso",
    "status": "active",
    "avatar_color": 0xFF6A4A9C,
}


def register(client: TestClient, email: str) -> dict[str, str]:
    result = client.post(
        "/auth/register",
        json={
            "name": "Profissional Teste",
            "email": email,
            "crefito": "CREFITO 0/000000-F",
            "password": "senha-segura-123",
        },
    )
    return {"Authorization": f"Bearer {result.headers['X-Session-Token']}"}


def test_participants_crud_isolation_and_persistence(tmp_path):
    database = tmp_path / "test.db"
    client = TestClient(create_app(database))
    owner = register(client, "fisio@example.com")
    other = register(client, "outro@example.com")
    endpoint = "/pilates/participants"

    assert client.get(endpoint).status_code == 401
    result = client.post(endpoint, json=PARTICIPANT, headers=owner)
    assert result.status_code == 201
    assert result.headers["Cache-Control"] == "no-store"
    participant = result.json()
    url = f"{endpoint}/{participant['id']}"
    assert client.get(endpoint, headers=other).json() == []
    assert client.get(url, headers=other).status_code == 404
    assert client.patch(url, json={"name": "Outro"}, headers=other).status_code == 404
    assert client.patch(url, json={"name": "", "status": "active"}, headers=owner).status_code == 422
    assert client.patch(url, json={"status": None}, headers=owner).status_code == 422
    assert client.patch(url, json={"owner_user_id": 2}, headers=owner).status_code == 422
    updated = client.patch(url, json={"status": "inactive", "class_name": "Turma Exemplo"}, headers=owner)
    assert updated.status_code == 200
    assert updated.json()["email"] == PARTICIPANT["email"]
    retry = client.post(endpoint, json=PARTICIPANT, headers=owner)
    assert retry.status_code == 200
    assert retry.json() == updated.json()
    assert len(client.get(endpoint, headers=owner).json()) == 1

    restarted = TestClient(create_app(database))
    login = restarted.post("/auth/login", json={"email": "fisio@example.com", "password": "senha-segura-123"})
    new_auth = {"Authorization": f"Bearer {login.headers['X-Session-Token']}"}
    assert restarted.get(url, headers=new_auth).json() == updated.json()


def test_participant_validation(tmp_path):
    client = TestClient(create_app(tmp_path / "test.db"))
    auth = register(client, "fisio@example.com")
    for change in (
        {"email": "invalido"},
        {"name": "   "},
        {"phone": ""},
        {"status": "unknown"},
        {"avatar_color": -1},
    ):
        assert client.post("/pilates/participants", json={**PARTICIPANT, **change}, headers=auth).status_code == 422
