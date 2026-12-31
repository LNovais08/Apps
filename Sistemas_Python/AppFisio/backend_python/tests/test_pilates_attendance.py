from datetime import datetime, timedelta, timezone

from fastapi.testclient import TestClient

from app.main import create_app
from test_patients import PATIENT
from test_pilates_classes import GROUP
from test_pilates_participants import PARTICIPANT, register


def setup_attendance(tmp_path):
    database = tmp_path / "test.db"
    client = TestClient(create_app(database))
    owner = register(client, "fisio@example.com")
    other = register(client, "outro@example.com")
    group = client.post("/pilates/classes", json={**GROUP, "capacity": 2}, headers=owner).json()
    participant = client.post("/pilates/participants", json=PARTICIPANT, headers=owner).json()
    patient = client.post("/patients", json=PATIENT, headers=owner).json()
    waiting = client.post(
        "/pilates/participants",
        json={**PARTICIPANT, "client_request_id": "waiting-example"},
        headers=owner,
    ).json()
    url = f"/pilates/classes/{group['id']}"
    for kind, person in (("participant", participant), ("patient", patient), ("participant", waiting)):
        assert client.post(f"{url}/enrollments/{kind}/{person['id']}", headers=owner).status_code == 200
    return database, client, owner, other, url, participant, patient, waiting


def test_lessons_states_corrections_archive_and_unlink(tmp_path):
    database, client, owner, other, url, participant, patient, waiting = setup_attendance(tmp_path)
    day = (datetime.now(timezone.utc) + timedelta(days=2)).date().isoformat()
    people = [
        {"kind": "participant", "person_id": participant["id"]},
        {"kind": "patient", "person_id": patient["id"]},
    ]
    payload = {"lesson_date": day, "lesson_time": "09:00", "utc_offset_minutes": -180, "people": people}
    first = client.post(f"{url}/lessons", json=payload, headers=owner)
    assert first.status_code == 201
    first = first.json()
    second = client.post(f"{url}/lessons", json={**payload, "lesson_time": "15:00"}, headers=owner).json()
    assert first["id"] != second["id"]
    assert first["lesson_time"] == "09:00" and first["utc_offset_minutes"] == -180
    lesson_url = f"/pilates/lessons/{first['id']}"
    duplicate = client.post(f"{lesson_url}/people", json={"people": people}, headers=owner)
    assert duplicate.status_code == 409
    assert client.post(
        f"{lesson_url}/people",
        json={"people": [{"kind": "participant", "person_id": waiting["id"]}]},
        headers=owner,
    ).status_code == 409
    assert len(client.get(lesson_url, headers=owner).json()["people"]) == 2
    record = first["people"][0]
    record_url = f"{lesson_url}/attendance/{record['id']}"
    for value in ("present", "late", "absent", "justified"):
        response = client.patch(record_url, json={"status": value}, headers=owner)
        assert response.status_code == 200
        assert response.json()["people"][0]["status"] == value
    changes = client.get(f"{record_url}/changes", headers=owner).json()
    assert [change["status"] for change in changes] == ["present", "late", "absent", "justified"]
    assert all(datetime.fromisoformat(change["recorded_at"]).utcoffset() == timedelta(0) for change in changes)
    assert client.get(f"/pilates/lessons/{second['id']}", headers=owner).json()["people"][0]["status"] is None
    assert client.get(lesson_url, headers=other).status_code == 404
    assert client.patch(record_url, json={"status": "present"}, headers=other).status_code == 404
    assert client.get(f"{record_url}/changes", headers=other).status_code == 404
    assert client.get(f"/pilates/attendance/history/participant/{participant['id']}", headers=other).status_code == 404
    assert client.delete(f"{url}/enrollments/participant/{participant['id']}", headers=owner).status_code == 204
    assert client.delete(url, headers=owner).status_code == 204
    assert client.get(lesson_url, headers=owner).json()["people"][0]["reference_name"] == participant["name"]
    assert client.patch(record_url, json={"status": "present"}, headers=owner).status_code == 200
    pending_url = f"{lesson_url}/attendance/{first['people'][1]['id']}"
    assert client.patch(pending_url, json={"status": "present"}, headers=owner).status_code == 409
    assert client.post(f"{url}/lessons", json=payload, headers=owner).status_code == 409
    assert client.post(f"{lesson_url}/people", json={"people": []}, headers=owner).status_code == 409
    assert client.post(f"{url}/restore", headers=owner).status_code == 200
    assert client.patch(pending_url, json={"status": "absent"}, headers=owner).status_code == 200
    history = client.get(f"/pilates/attendance/history/participant/{participant['id']}", headers=owner).json()
    assert len(history) == 2 and history[0]["kind"] == "participant"
    patient_history = client.get(f"/pilates/attendance/history/patient/{patient['id']}", headers=owner).json()
    assert len(patient_history) == 2 and patient_history[0]["kind"] == "patient"
    restarted = TestClient(create_app(database))
    assert restarted.get(lesson_url, headers=owner).json()["people"][0]["status"] == "present"
    assert len(restarted.get(f"{record_url}/changes", headers=owner).json()) == 5


def test_retroactive_selection_must_be_confirmed_and_owned(tmp_path):
    _, client, owner, other, url, participant, _, waiting = setup_attendance(tmp_path)
    day = (datetime.now(timezone.utc) - timedelta(days=2)).date().isoformat()
    selection = [{"kind": "participant", "person_id": participant["id"]}]
    payload = {"lesson_date": day, "lesson_time": None, "utc_offset_minutes": 840, "people": selection}
    assert client.post(f"{url}/lessons", json=payload, headers=owner).status_code == 409
    assert client.get(f"{url}/lessons", headers=owner).json() == []
    result = client.post(f"{url}/lessons", json={**payload, "historical_confirmed": True}, headers=owner)
    assert result.status_code == 201
    lesson = result.json()
    assert len(lesson["people"]) == 1
    assert lesson["people"][0]["person_id"] == participant["id"]
    lesson_url = f"/pilates/lessons/{lesson['id']}"
    add = {"people": [{"kind": "participant", "person_id": waiting["id"]}]}
    assert client.post(f"{lesson_url}/people", json=add, headers=owner).status_code == 409
    assert client.post(f"{lesson_url}/people", json={**add, "historical_confirmed": True}, headers=owner).status_code == 200
    assert client.post(f"{url}/lessons", json={**payload, "historical_confirmed": True}, headers=other).status_code == 404
    assert client.post(f"{url}/lessons", json={**payload, "lesson_time": "25:00"}, headers=owner).status_code == 422


def test_same_day_past_time_is_retroactive_in_lesson_timezone(tmp_path):
    _, client, owner, _, url, participant, _, _ = setup_attendance(tmp_path)
    local_now = datetime.now(timezone(timedelta(hours=14)))
    earlier = local_now - timedelta(minutes=5)
    payload = {
        "lesson_date": earlier.date().isoformat(),
        "lesson_time": earlier.strftime("%H:%M"),
        "utc_offset_minutes": 840,
        "people": [{"kind": "participant", "person_id": participant["id"]}],
    }
    assert client.post(f"{url}/lessons", json=payload, headers=owner).status_code == 409
    result = client.post(f"{url}/lessons", json={**payload, "historical_confirmed": True}, headers=owner)
    assert result.status_code == 201
    assert result.json()["lesson_time"] == payload["lesson_time"]
