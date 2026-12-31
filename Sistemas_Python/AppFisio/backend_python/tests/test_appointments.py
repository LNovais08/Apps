import sqlite3

import pytest

from tests.test_patients import PATIENT, make_client, sign_up

SESSION = {
    "client_request_id": "session-0001",
    "start_time": "2030-05-10T14:00:00.000",
    "end_time": "2030-05-10T14:50:00.000",
    "type": "treatment",
    "room": "Sala 1",
    "notes": "Evolução de teste.",
}


def setup(tmp_path):
    client = make_client(tmp_path)
    auth = sign_up(client)
    patient = client.post("/patients", json=PATIENT, headers=auth).json()
    return client, auth, {**SESSION, "patient_id": patient["id"]}


def test_create_update_and_list_sessions(tmp_path) -> None:
    client, auth, payload = setup(tmp_path)

    created = client.post("/sessions", json=payload, headers=auth)
    assert created.status_code == 201
    assert created.headers["Cache-Control"] == "no-store"
    session = created.json()
    assert session["status"] == "scheduled"
    assert session["patient"]["name"] == PATIENT["name"]
    assert session["patient"]["last_session"] is None

    retry = client.post("/sessions", json=payload, headers=auth)
    assert retry.status_code == 200 and retry.json() == session

    updated = client.patch(
        f"/sessions/{session['id']}",
        json={"status": "completed", "room": None},
        headers=auth,
    ).json()
    assert updated["status"] == "completed" and updated["room"] is None
    assert updated["notes"] == "Evolução de teste."
    assert updated["patient"]["last_session"] == "2030-05-10T14:00:00"

    by_patient = f"/sessions?patient_id={payload['patient_id']}"
    assert client.get(by_patient, headers=auth).json() == [updated]
    assert client.get("/sessions?patient_id=outro", headers=auth).json() == []

    restarted = make_client(tmp_path)
    assert restarted.get("/sessions", headers=auth).json() == [updated]


def test_archiving_keeps_history_and_blocks_new_sessions(tmp_path) -> None:
    client, auth, payload = setup(tmp_path)
    session = client.post("/sessions", json=payload, headers=auth).json()

    client.delete(f"/patients/{payload['patient_id']}", headers=auth)

    kept = client.get("/sessions", headers=auth).json()
    assert [item["id"] for item in kept] == [session["id"]]
    assert kept[0]["patient"]["archived"] is True
    blocked = client.post(
        "/sessions",
        json={**payload, "client_request_id": "session-0002"},
        headers=auth,
    )
    assert blocked.status_code == 409
    cancelled = client.patch(
        f"/sessions/{session['id']}", json={"status": "cancelled"}, headers=auth
    )
    assert cancelled.status_code == 200

    # A integridade do banco impede apagar um paciente com histórico.
    connection = sqlite3.connect(tmp_path / "test.db")
    connection.execute("PRAGMA foreign_keys = ON")
    with pytest.raises(sqlite3.IntegrityError):
        connection.execute("DELETE FROM patients")
    connection.close()


@pytest.mark.parametrize(
    "change",
    [
        {"end_time": "2030-05-10T14:00:00"},
        {"end_time": "2030-05-12T14:00:00"},
        {"start_time": "2030-05-10T14:00:00Z"},
        {"type": "outro"},
        {"status": None},
        {"room": "x" * 101},
    ],
)
def test_invalid_session_data_is_rejected(tmp_path, change) -> None:
    client, auth, payload = setup(tmp_path)

    response = client.post("/sessions", json={**payload, **change}, headers=auth)
    assert response.status_code == 422
    session = client.post("/sessions", json=payload, headers=auth).json()
    url = f"/sessions/{session['id']}"
    assert client.patch(url, json=change, headers=auth).status_code == 422
    assert client.get("/sessions", headers=auth).json() == [session]


def test_professionals_cannot_access_each_other_sessions(tmp_path) -> None:
    client, auth, payload = setup(tmp_path)
    session = client.post("/sessions", json=payload, headers=auth).json()
    other = sign_up(client, "outro@example.com")

    assert client.get("/sessions", headers=other).json() == []
    assert client.post("/sessions", json=payload, headers=other).status_code == 404
    url = f"/sessions/{session['id']}"
    assert client.patch(url, json={"notes": "X"}, headers=other).status_code == 404


def test_old_patients_table_is_migrated_without_losing_data(tmp_path) -> None:
    client, auth, payload = setup(tmp_path)
    connection = sqlite3.connect(tmp_path / "test.db")
    connection.execute("ALTER TABLE patients DROP COLUMN archived_at")
    connection.close()

    listed = make_client(tmp_path).get("/patients", headers=auth).json()

    assert [item["id"] for item in listed] == [payload["patient_id"]]
    assert listed[0]["archived"] is False
