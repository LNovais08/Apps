import sqlite3
from concurrent.futures import ThreadPoolExecutor

from fastapi.testclient import TestClient

from app.main import create_app
from test_pilates_participants import PARTICIPANT, register
from test_patients import PATIENT


GROUP = {
    "client_request_id": "group-test-1",
    "name": "Turma Exemplo",
    "schedule": "Segunda 10:00",
    "instructor": "Instrutora Fictícia",
    "capacity": 4,
    "color": 0xFF6A4A9C,
}


def test_classes_links_archive_restore_and_restart(tmp_path):
    database = tmp_path / "test.db"
    client = TestClient(create_app(database))
    owner = register(client, "fisio@example.com")
    other = register(client, "outro@example.com")
    base = "/pilates/classes"
    participant = client.post(
        "/pilates/participants", json={**PARTICIPANT, "class_name": GROUP["name"]}, headers=owner
    ).json()
    participant_id = participant["id"]
    first = client.post(base, json=GROUP, headers=owner)
    assert first.status_code == 201
    assert first.headers["Cache-Control"] == "no-store"
    group = first.json()
    class_url = f"{base}/{group['id']}"
    links = f"/pilates/participants/{participant_id}/classes"
    assert client.get(links, headers=owner).json() == []
    assert client.get(base).status_code == 401
    assert client.get(class_url, headers=other).status_code == 404
    assert client.post(f"{class_url}/participants/{participant_id}", headers=other).status_code == 404

    other_group = client.post(base, json={**GROUP, "client_request_id": "group-test-2"}, headers=owner).json()
    for group_id in [group["id"], other_group["id"]]:
        link = f"{base}/{group_id}/participants/{participant_id}"
        assert client.post(link, headers=owner).status_code == 204
        assert client.post(link, headers=owner).status_code == 204
    assert len(client.get(links, headers=owner).json()) == 2
    assert client.get(class_url, headers=owner).json()["participant_count"] == 1
    assert client.patch(class_url, json={"name": "Nova Turma"}, headers=owner).json()["name"] == "Nova Turma"
    assert client.post(base, json=GROUP, headers=owner).json()["name"] == "Nova Turma"
    assert client.delete(class_url, headers=owner).status_code == 204
    assert client.patch(class_url, json={"name": "X"}, headers=owner).status_code == 409
    assert client.post(f"{class_url}/participants/{participant_id}", headers=owner).status_code == 409
    another = client.post(
        "/pilates/participants",
        json={**PARTICIPANT, "client_request_id": "pilates-test-2"},
        headers=owner,
    ).json()
    assert client.post(f"{class_url}/participants/{another['id']}", headers=owner).status_code == 409
    assert client.get(f"/pilates/participants/{another['id']}/classes", headers=owner).json() == []
    assert len(client.get(base, headers=owner).json()) == 1
    assert client.get(f"{base}?archived=true", headers=owner).json()[0]["participant_count"] == 1
    assert client.get(f"/pilates/participants/{participant_id}", headers=owner).json() == participant
    assert any(item["archived"] for item in client.get(links, headers=owner).json())

    restarted = TestClient(create_app(database))
    token = restarted.post("/auth/login", json={"email": "fisio@example.com", "password": "senha-segura-123"}).headers["X-Session-Token"]
    auth = {"Authorization": f"Bearer {token}"}
    assert restarted.post(f"{class_url}/restore", headers=auth).json()["participant_count"] == 1
    assert len(restarted.get(links, headers=auth).json()) == 2
    assert restarted.post(f"{class_url}/participants/{participant_id}", headers=auth).status_code == 204


def test_classes_validate_and_isolate_links(tmp_path):
    client = TestClient(create_app(tmp_path / "test.db"))
    owner = register(client, "fisio@example.com")
    other = register(client, "outro@example.com")
    participant = client.post("/pilates/participants", json=PARTICIPANT, headers=other).json()
    group = client.post("/pilates/classes", json=GROUP, headers=owner).json()
    assert client.post(
        f"/pilates/classes/{group['id']}/participants/{participant['id']}", headers=owner
    ).status_code == 404
    for change in ({"capacity": 0}, {"name": " "}, {"owner_user_id": 1}, {"color": None}):
        assert client.post("/pilates/classes", json={**GROUP, **change}, headers=owner).status_code == 422


def test_enrollments_waitlist_capacity_and_persistence(tmp_path):
    database = tmp_path / "test.db"
    client = TestClient(create_app(database))
    owner = register(client, "fisio@example.com")
    other = register(client, "outro@example.com")
    group = client.post("/pilates/classes", json={**GROUP, "capacity": 2}, headers=owner).json()
    url = f"/pilates/classes/{group['id']}"
    participants = [
        client.post(
            "/pilates/participants",
            json={**PARTICIPANT, "name": f"Participante {i}", "client_request_id": f"participant-{i}"},
            headers=owner,
        ).json()
        for i in range(3)
    ]
    patient = client.post("/patients", json=PATIENT, headers=owner).json()
    entries = [
        f"{url}/enrollments/participant/{participants[0]['id']}",
        f"{url}/enrollments/patient/{patient['id']}",
        f"{url}/enrollments/participant/{participants[1]['id']}",
        f"{url}/enrollments/participant/{participants[2]['id']}",
    ]
    assert [client.post(entry, headers=owner).json()["status"] for entry in entries] == [
        "confirmed", "confirmed", "waiting", "waiting",
    ]
    assert client.post(entries[2], headers=owner).json()["status"] == "waiting"
    assert client.get(url, headers=owner).json()["participant_count"] == 2
    assert client.get(url, headers=owner).json()["waiting_count"] == 2
    assert client.get(f"{url}/enrollments", headers=other).status_code == 404
    assert client.delete(entries[0], headers=owner).status_code == 204
    rows = client.get(f"{url}/enrollments", headers=owner).json()
    assert [(row["person_id"], row["status"]) for row in rows] == [
        (patient["id"], "confirmed"),
        (participants[1]["id"], "confirmed"),
        (participants[2]["id"], "waiting"),
    ]
    assert client.patch(url, json={"capacity": 1}, headers=owner).status_code == 200
    rows = client.get(f"{url}/enrollments", headers=owner).json()
    assert [(row["person_id"], row["status"]) for row in rows] == [
        (participants[1]["id"], "confirmed"),
        (participants[2]["id"], "waiting"),
        (patient["id"], "waiting"),
    ]
    assert client.patch(url, json={"capacity": 3}, headers=owner).json()["participant_count"] == 3
    restarted = TestClient(create_app(database))
    assert restarted.get(f"{url}/enrollments", headers=owner).json() == client.get(
        f"{url}/enrollments", headers=owner
    ).json()


def test_existing_links_migrate_once_without_resurrection(tmp_path):
    database = tmp_path / "test.db"
    client = TestClient(create_app(database))
    owner = register(client, "fisio@example.com")
    group = client.post("/pilates/classes", json=GROUP, headers=owner).json()
    participant = client.post("/pilates/participants", json=PARTICIPANT, headers=owner).json()
    with sqlite3.connect(database) as connection:
        connection.execute("DROP TABLE pilates_enrollments")
        connection.execute(
            "INSERT INTO pilates_class_participants (class_id, participant_id) VALUES (?, ?)",
            (group["id"], participant["id"]),
        )
    restarted = TestClient(create_app(database))
    url = f"/pilates/classes/{group['id']}"
    assert restarted.get(url, headers=owner).json()["participant_count"] == 1
    enrollment = f"{url}/enrollments/participant/{participant['id']}"
    assert restarted.delete(enrollment, headers=owner).status_code == 204
    assert restarted.get(url, headers=owner).json()["participant_count"] == 0
    assert TestClient(create_app(database)).get(url, headers=owner).json()["participant_count"] == 0


def test_simultaneous_enrollments_do_not_exceed_capacity(tmp_path):
    client = TestClient(create_app(tmp_path / "test.db"))
    owner = register(client, "fisio@example.com")
    group = client.post("/pilates/classes", json={**GROUP, "capacity": 1}, headers=owner).json()
    participants = [
        client.post(
            "/pilates/participants",
            json={**PARTICIPANT, "client_request_id": f"participant-{i}"},
            headers=owner,
        ).json()
        for i in range(2)
    ]
    url = f"/pilates/classes/{group['id']}"
    with ThreadPoolExecutor(max_workers=2) as executor:
        results = list(executor.map(
            lambda p: client.post(f"{url}/enrollments/participant/{p['id']}", headers=owner),
            participants,
        ))
    assert sorted(result.json()["status"] for result in results) == ["confirmed", "waiting"]
    assert client.get(url, headers=owner).json()["participant_count"] == 1
