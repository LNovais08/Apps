"""Turmas de Pilates e vínculos explícitos de participantes."""

import sqlite3
import uuid
from collections.abc import Callable
from contextlib import closing
from datetime import datetime
from typing import Annotated, Literal

from fastapi import APIRouter, Depends, HTTPException, Response, status
from pydantic import BaseModel, ConfigDict, Field, ValidationInfo, field_validator


def create_pilates_classes_tables(connection: sqlite3.Connection) -> None:
    connection.execute(
        """CREATE TABLE IF NOT EXISTS pilates_classes (
            id TEXT PRIMARY KEY,
            owner_user_id INTEGER NOT NULL REFERENCES users(id),
            client_request_id TEXT NOT NULL,
            name TEXT NOT NULL,
            schedule TEXT NOT NULL,
            instructor TEXT NOT NULL,
            capacity INTEGER NOT NULL CHECK(capacity > 0),
            color INTEGER NOT NULL,
            archived_at TEXT,
            UNIQUE(owner_user_id, client_request_id)
        )"""
    )
    connection.execute(
        """CREATE TABLE IF NOT EXISTS pilates_class_participants (
            class_id TEXT NOT NULL REFERENCES pilates_classes(id),
            participant_id TEXT NOT NULL REFERENCES pilates_participants(id),
            PRIMARY KEY(class_id, participant_id)
        )"""
    )
    connection.execute("SAVEPOINT pilates_enrollment_migration")
    try:
        exists = connection.execute(
            "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'pilates_enrollments'"
        ).fetchone()
        connection.execute(
            """CREATE TABLE IF NOT EXISTS pilates_enrollments (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                class_id TEXT NOT NULL REFERENCES pilates_classes(id),
                participant_id TEXT REFERENCES pilates_participants(id),
                patient_id TEXT REFERENCES patients(id),
                status TEXT NOT NULL CHECK(status IN ('confirmed', 'waiting')),
                wait_order INTEGER,
                CHECK((participant_id IS NULL) != (patient_id IS NULL)),
                CHECK((status = 'waiting') = (wait_order IS NOT NULL)),
                UNIQUE(class_id, participant_id),
                UNIQUE(class_id, patient_id)
            )"""
        )
        if not exists:
            connection.execute(
                """INSERT INTO pilates_enrollments (class_id, participant_id, status)
                   SELECT class_id, participant_id, 'confirmed'
                   FROM pilates_class_participants ORDER BY rowid"""
            )
        connection.execute("RELEASE SAVEPOINT pilates_enrollment_migration")
    except Exception:
        connection.execute("ROLLBACK TO SAVEPOINT pilates_enrollment_migration")
        connection.execute("RELEASE SAVEPOINT pilates_enrollment_migration")
        raise


class _Fields(BaseModel):
    model_config = ConfigDict(extra="forbid")

    @field_validator("name", "schedule", "instructor", check_fields=False)
    @classmethod
    def validate_text(cls, value: str | None, info: ValidationInfo) -> str:
        if value is None or not value.strip():
            raise ValueError("Campo obrigatório.")
        value = value.strip()
        if len(value) > 150:
            raise ValueError("Use no máximo 150 caracteres.")
        return value

    @field_validator("capacity", "color", check_fields=False)
    @classmethod
    def reject_null(cls, value: int | None) -> int:
        if value is None:
            raise ValueError("Campo obrigatório.")
        return value


class ClassCreate(_Fields):
    client_request_id: Annotated[
        str, Field(min_length=8, max_length=64, pattern=r"^[A-Za-z0-9-]+$")
    ]
    name: str
    schedule: str
    instructor: str
    capacity: Annotated[int, Field(ge=1, le=10000)]
    color: Annotated[int, Field(ge=0, le=0xFFFFFFFF)]


class ClassUpdate(_Fields):
    name: str | None = None
    schedule: str | None = None
    instructor: str | None = None
    capacity: Annotated[int | None, Field(ge=1, le=10000)] = None
    color: Annotated[int | None, Field(ge=0, le=0xFFFFFFFF)] = None


class ClassResponse(BaseModel):
    id: str
    name: str
    schedule: str
    instructor: str
    capacity: int
    color: int
    archived: bool
    participant_count: int
    waiting_count: int
    enrollment_status: Literal["confirmed", "waiting"] | None = None


class EnrollmentResponse(BaseModel):
    kind: Literal["participant", "patient"]
    person_id: str
    name: str
    status: Literal["confirmed", "waiting"]


_SELECT = """SELECT c.id, c.name, c.schedule, c.instructor, c.capacity, c.color,
    c.archived_at IS NOT NULL AS archived,
    (SELECT COUNT(*) FROM pilates_enrollments e WHERE e.class_id = c.id AND e.status = 'confirmed')
    AS participant_count,
    (SELECT COUNT(*) FROM pilates_enrollments e WHERE e.class_id = c.id AND e.status = 'waiting')
    AS waiting_count FROM pilates_classes c"""


def create_pilates_classes_router(
    connect_database: Callable[[], sqlite3.Connection],
    current_user_id: Callable[..., int],
) -> APIRouter:
    router = APIRouter(prefix="/pilates", tags=["pilates"])
    UserId = Annotated[int, Depends(current_user_id)]

    def fetch(connection: sqlite3.Connection, class_id: str, user_id: int) -> ClassResponse:
        row = connection.execute(
            _SELECT + " WHERE c.id = ? AND c.owner_user_id = ?", (class_id, user_id)
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Turma não encontrada.")
        return ClassResponse(**dict(row))

    def require_participant(connection: sqlite3.Connection, participant_id: str, user_id: int):
        if not connection.execute(
            "SELECT 1 FROM pilates_participants WHERE id = ? AND owner_user_id = ?",
            (participant_id, user_id),
        ).fetchone():
            raise HTTPException(status_code=404, detail="Participante não encontrado.")

    def next_wait_order(connection: sqlite3.Connection, class_id: str) -> int:
        return connection.execute(
            "SELECT COALESCE(MAX(wait_order), 0) + 1 FROM pilates_enrollments WHERE class_id = ?",
            (class_id,),
        ).fetchone()[0]

    def rebalance(connection: sqlite3.Connection, group: ClassResponse) -> None:
        excess = group.participant_count - group.capacity
        if excess > 0:
            confirmed = connection.execute(
                "SELECT id FROM pilates_enrollments WHERE class_id = ? AND status = 'confirmed' ORDER BY id LIMIT ?",
                (group.id, excess),
            ).fetchall()
            order = next_wait_order(connection, group.id)
            for entry in confirmed:
                connection.execute(
                    "UPDATE pilates_enrollments SET status = 'waiting', wait_order = ? WHERE id = ?",
                    (order, entry["id"]),
                )
                order += 1
        elif excess < 0:
            waiting = connection.execute(
                "SELECT id FROM pilates_enrollments WHERE class_id = ? AND status = 'waiting' ORDER BY wait_order, id LIMIT ?",
                (group.id, -excess),
            ).fetchall()
            for entry in waiting:
                connection.execute(
                    "UPDATE pilates_enrollments SET status = 'confirmed', wait_order = NULL WHERE id = ?",
                    (entry["id"],),
                )

    def enroll(connection: sqlite3.Connection, class_id: str, kind: str, person_id: str, user_id: int):
        group = fetch(connection, class_id, user_id)
        if group.archived:
            raise HTTPException(status_code=409, detail="Turma arquivada.")
        if kind == "participant":
            require_participant(connection, person_id, user_id)
            column = "participant_id"
        elif kind == "patient":
            if not connection.execute(
                "SELECT 1 FROM patients WHERE id = ? AND owner_user_id = ? AND archived_at IS NULL",
                (person_id, user_id),
            ).fetchone():
                raise HTTPException(status_code=404, detail="Paciente ativo não encontrado.")
            column = "patient_id"
        else:
            raise HTTPException(status_code=404, detail="Tipo de inscrição inválido.")
        existing = connection.execute(
            f"SELECT status FROM pilates_enrollments WHERE class_id = ? AND {column} = ?",
            (class_id, person_id),
        ).fetchone()
        if existing:
            return existing["status"]
        waiting = group.participant_count >= group.capacity or group.waiting_count > 0
        connection.execute(
            f"INSERT INTO pilates_enrollments (class_id, {column}, status, wait_order) VALUES (?, ?, ?, ?)",
            (class_id, person_id, "waiting" if waiting else "confirmed",
             next_wait_order(connection, class_id) if waiting else None),
        )
        return "waiting" if waiting else "confirmed"

    @router.get("/classes", response_model=list[ClassResponse])
    def list_classes(user_id: UserId, archived: bool = False):
        with closing(connect_database()) as connection:
            rows = connection.execute(
                _SELECT + " WHERE c.owner_user_id = ? AND (c.archived_at IS NOT NULL) = ? ORDER BY c.rowid DESC",
                (user_id, archived),
            ).fetchall()
            return [ClassResponse(**dict(row)) for row in rows]

    @router.get("/classes/{class_id}", response_model=ClassResponse)
    def get_class(class_id: str, user_id: UserId):
        with closing(connect_database()) as connection:
            return fetch(connection, class_id, user_id)

    @router.post("/classes", response_model=ClassResponse, status_code=201)
    def create_class(payload: ClassCreate, user_id: UserId, response: Response):
        new_id = str(uuid.uuid4())
        with closing(connect_database()) as connection, connection:
            connection.execute(
                """INSERT INTO pilates_classes
                (id, owner_user_id, client_request_id, name, schedule, instructor, capacity, color)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(owner_user_id, client_request_id) DO NOTHING""",
                (new_id, user_id, payload.client_request_id, payload.name, payload.schedule,
                 payload.instructor, payload.capacity, payload.color),
            )
            row = connection.execute(
                "SELECT id FROM pilates_classes WHERE owner_user_id = ? AND client_request_id = ?",
                (user_id, payload.client_request_id),
            ).fetchone()
            if row["id"] != new_id:
                response.status_code = 200
            return fetch(connection, row["id"], user_id)

    @router.patch("/classes/{class_id}", response_model=ClassResponse)
    def update_class(class_id: str, payload: ClassUpdate, user_id: UserId):
        values = payload.model_dump(exclude_unset=True)
        with closing(connect_database()) as connection, connection:
            connection.execute("BEGIN IMMEDIATE")
            current = fetch(connection, class_id, user_id)
            if current.archived:
                raise HTTPException(status_code=409, detail="Restaure a turma antes de alterá-la.")
            if values:
                assignments = ", ".join(f"{key} = ?" for key in values)
                connection.execute(
                    f"UPDATE pilates_classes SET {assignments} WHERE id = ? AND owner_user_id = ?",
                    (*values.values(), class_id, user_id),
                )
            if "capacity" in values and values["capacity"] != current.capacity:
                rebalance(connection, fetch(connection, class_id, user_id))
            return fetch(connection, class_id, user_id)

    @router.delete("/classes/{class_id}", status_code=status.HTTP_204_NO_CONTENT)
    def archive_class(class_id: str, user_id: UserId):
        with closing(connect_database()) as connection, connection:
            result = connection.execute(
                "UPDATE pilates_classes SET archived_at = COALESCE(archived_at, ?) WHERE id = ? AND owner_user_id = ?",
                (datetime.now().isoformat(timespec="seconds"), class_id, user_id),
            )
            if not result.rowcount:
                raise HTTPException(status_code=404, detail="Turma não encontrada.")

    @router.post("/classes/{class_id}/restore", response_model=ClassResponse)
    def restore_class(class_id: str, user_id: UserId):
        with closing(connect_database()) as connection, connection:
            connection.execute(
                "UPDATE pilates_classes SET archived_at = NULL WHERE id = ? AND owner_user_id = ?",
                (class_id, user_id),
            )
            return fetch(connection, class_id, user_id)

    @router.post("/classes/{class_id}/participants/{participant_id}", status_code=204)
    def link_participant(class_id: str, participant_id: str, user_id: UserId):
        with closing(connect_database()) as connection, connection:
            connection.execute("BEGIN IMMEDIATE")
            if enroll(connection, class_id, "participant", participant_id, user_id) == "waiting":
                raise HTTPException(
                    status_code=409,
                    detail="Turma cheia. Use a versão atualizada do aplicativo para entrar na lista de espera.",
                )

    @router.get("/classes/{class_id}/enrollments", response_model=list[EnrollmentResponse])
    def list_enrollments(class_id: str, user_id: UserId):
        with closing(connect_database()) as connection:
            fetch(connection, class_id, user_id)
            rows = connection.execute(
                """SELECT CASE WHEN e.participant_id IS NOT NULL THEN 'participant' ELSE 'patient' END AS kind,
                          COALESCE(e.participant_id, e.patient_id) AS person_id,
                          COALESCE(p.name, t.name) AS name, e.status
                   FROM pilates_enrollments e
                   LEFT JOIN pilates_participants p ON p.id = e.participant_id
                   LEFT JOIN patients t ON t.id = e.patient_id
                   WHERE e.class_id = ?
                   ORDER BY e.status = 'waiting', e.wait_order, e.id""",
                (class_id,),
            ).fetchall()
            return [EnrollmentResponse(**dict(row)) for row in rows]

    @router.post("/classes/{class_id}/enrollments/{kind}/{person_id}")
    def enroll_person(class_id: str, kind: str, person_id: str, user_id: UserId):
        with closing(connect_database()) as connection, connection:
            connection.execute("BEGIN IMMEDIATE")
            return {"status": enroll(connection, class_id, kind, person_id, user_id)}

    @router.delete("/classes/{class_id}/enrollments/{kind}/{person_id}", status_code=204)
    def remove_enrollment(class_id: str, kind: str, person_id: str, user_id: UserId):
        with closing(connect_database()) as connection, connection:
            connection.execute("BEGIN IMMEDIATE")
            group = fetch(connection, class_id, user_id)
            if group.archived:
                raise HTTPException(status_code=409, detail="Turma arquivada.")
            if kind not in ("participant", "patient"):
                raise HTTPException(status_code=404, detail="Tipo de inscrição inválido.")
            column = "participant_id" if kind == "participant" else "patient_id"
            deleted = connection.execute(
                f"DELETE FROM pilates_enrollments WHERE class_id = ? AND {column} = ?",
                (class_id, person_id),
            )
            if not deleted.rowcount:
                raise HTTPException(status_code=404, detail="Inscrição não encontrada.")
            rebalance(connection, fetch(connection, class_id, user_id))

    @router.get("/participants/{participant_id}/classes", response_model=list[ClassResponse])
    def participant_classes(participant_id: str, user_id: UserId):
        with closing(connect_database()) as connection:
            require_participant(connection, participant_id, user_id)
            rows = connection.execute(
                _SELECT.replace(" FROM pilates_classes c", ", cp.status AS enrollment_status FROM pilates_classes c")
                + """ JOIN pilates_enrollments cp ON cp.class_id = c.id
                WHERE cp.participant_id = ? AND c.owner_user_id = ? ORDER BY c.name""",
                (participant_id, user_id),
            ).fetchall()
            return [ClassResponse(**dict(row)) for row in rows]

    return router
