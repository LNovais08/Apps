"""Ocorrências e frequências de Pilates, independentes das inscrições atuais."""

import sqlite3
import uuid
from collections.abc import Callable
from contextlib import closing
from datetime import date, datetime, time, timedelta, timezone
from typing import Annotated, Literal

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, ConfigDict, Field

PersonKind = Literal["participant", "patient"]
AttendanceStatus = Literal["present", "absent", "late", "justified"]


def create_pilates_attendance_tables(connection: sqlite3.Connection) -> None:
    connection.execute(
        """CREATE TABLE IF NOT EXISTS pilates_lessons (
            id TEXT PRIMARY KEY,
            class_id TEXT NOT NULL REFERENCES pilates_classes(id),
            lesson_date TEXT NOT NULL,
            lesson_time TEXT,
            utc_offset_minutes INTEGER NOT NULL,
            created_at TEXT NOT NULL
        )"""
    )
    connection.execute(
        """CREATE TABLE IF NOT EXISTS pilates_attendance (
            id TEXT PRIMARY KEY,
            lesson_id TEXT NOT NULL REFERENCES pilates_lessons(id),
            kind TEXT NOT NULL CHECK(kind IN ('participant', 'patient')),
            person_id TEXT NOT NULL,
            reference_name TEXT NOT NULL,
            status TEXT CHECK(status IN ('present', 'absent', 'late', 'justified')),
            created_at TEXT NOT NULL,
            updated_at TEXT,
            UNIQUE(lesson_id, kind, person_id)
        )"""
    )
    connection.execute(
        """CREATE TABLE IF NOT EXISTS pilates_attendance_changes (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            attendance_id TEXT NOT NULL REFERENCES pilates_attendance(id),
            status TEXT NOT NULL CHECK(status IN ('present', 'absent', 'late', 'justified')),
            recorded_at TEXT NOT NULL
        )"""
    )
    connection.execute(
        "CREATE INDEX IF NOT EXISTS idx_pilates_attendance_person "
        "ON pilates_attendance(kind, person_id)"
    )


class PersonInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    kind: PersonKind
    person_id: Annotated[str, Field(min_length=1, max_length=100)]


class LessonInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    lesson_date: date
    lesson_time: Annotated[str, Field(pattern=r"^(?:[01]\d|2[0-3]):[0-5]\d$")] | None = None
    utc_offset_minutes: Annotated[int, Field(ge=-840, le=840)]
    people: list[PersonInput]
    historical_confirmed: bool = False


class PeopleInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    people: list[PersonInput]
    historical_confirmed: bool = False


class StatusInput(BaseModel):
    model_config = ConfigDict(extra="forbid")
    status: AttendanceStatus


def _now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="microseconds")


def create_pilates_attendance_router(
    connect_database: Callable[[], sqlite3.Connection],
    current_user_id: Callable[..., int],
) -> APIRouter:
    router = APIRouter(prefix="/pilates", tags=["pilates"])
    UserId = Annotated[int, Depends(current_user_id)]

    def group_for(connection: sqlite3.Connection, class_id: str, user_id: int):
        row = connection.execute(
            "SELECT id, name, archived_at FROM pilates_classes WHERE id = ? AND owner_user_id = ?",
            (class_id, user_id),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Turma não encontrada.")
        return row

    def lesson_for(connection: sqlite3.Connection, lesson_id: str, user_id: int):
        row = connection.execute(
            """SELECT l.*, c.name AS class_name, c.archived_at
               FROM pilates_lessons l JOIN pilates_classes c ON c.id = l.class_id
               WHERE l.id = ? AND c.owner_user_id = ?""",
            (lesson_id, user_id),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Aula não encontrada.")
        return row

    def is_historical(lesson_date: str, lesson_time: str | None, offset: int) -> bool:
        local_now = datetime.now(timezone(timedelta(minutes=offset)))
        day = date.fromisoformat(lesson_date)
        if lesson_time is None:
            return day < local_now.date()
        return datetime.combine(day, time.fromisoformat(lesson_time), local_now.tzinfo) < local_now

    def add_people(
        connection: sqlite3.Connection,
        lesson,
        people: list[PersonInput],
        confirmed: bool,
        user_id: int,
    ) -> None:
        if lesson["archived_at"] is not None:
            raise HTTPException(status_code=409, detail="Turma arquivada.")
        historical = is_historical(
            lesson["lesson_date"], lesson["lesson_time"], lesson["utc_offset_minutes"]
        )
        if historical and not confirmed:
            raise HTTPException(
                status_code=409,
                detail="Confirme manualmente as pessoas da aula retroativa.",
            )
        identities = [(person.kind, person.person_id) for person in people]
        if len(set(identities)) != len(identities):
            raise HTTPException(status_code=409, detail="Pessoa repetida na lista.")
        for person in people:
            table = "pilates_participants" if person.kind == "participant" else "patients"
            row = connection.execute(
                f"SELECT name FROM {table} WHERE id = ? AND owner_user_id = ?",
                (person.person_id, user_id),
            ).fetchone()
            if row is None:
                raise HTTPException(status_code=404, detail="Pessoa não encontrada.")
            if not historical:
                column = "participant_id" if person.kind == "participant" else "patient_id"
                enrolled = connection.execute(
                    f"""SELECT 1 FROM pilates_enrollments WHERE class_id = ?
                        AND {column} = ? AND status = 'confirmed'""",
                    (lesson["class_id"], person.person_id),
                ).fetchone()
                if enrolled is None:
                    raise HTTPException(status_code=409, detail="Pessoa não possui inscrição confirmada.")
            exists = connection.execute(
                "SELECT 1 FROM pilates_attendance WHERE lesson_id = ? AND kind = ? AND person_id = ?",
                (lesson["id"], person.kind, person.person_id),
            ).fetchone()
            if exists:
                raise HTTPException(status_code=409, detail="Pessoa já está nesta aula.")
            connection.execute(
                """INSERT INTO pilates_attendance
                   (id, lesson_id, kind, person_id, reference_name, created_at)
                   VALUES (?, ?, ?, ?, ?, ?)""",
                (str(uuid.uuid4()), lesson["id"], person.kind, person.person_id, row["name"], _now()),
            )

    def lesson_response(connection: sqlite3.Connection, lesson) -> dict:
        people = connection.execute(
            """SELECT id, kind, person_id, reference_name, status, created_at, updated_at
               FROM pilates_attendance WHERE lesson_id = ? ORDER BY rowid""",
            (lesson["id"],),
        ).fetchall()
        return {
            "id": lesson["id"],
            "class_id": lesson["class_id"],
            "class_name": lesson["class_name"],
            "archived": lesson["archived_at"] is not None,
            "lesson_date": lesson["lesson_date"],
            "lesson_time": lesson["lesson_time"],
            "utc_offset_minutes": lesson["utc_offset_minutes"],
            "created_at": lesson["created_at"],
            "people": [dict(row) for row in people],
        }

    @router.get("/classes/{class_id}/lessons")
    def list_lessons(class_id: str, user_id: UserId):
        with closing(connect_database()) as connection:
            group_for(connection, class_id, user_id)
            rows = connection.execute(
                """SELECT l.*, c.name AS class_name, c.archived_at
                   FROM pilates_lessons l JOIN pilates_classes c ON c.id = l.class_id
                   WHERE l.class_id = ? ORDER BY l.lesson_date DESC, l.lesson_time DESC, l.created_at DESC""",
                (class_id,),
            ).fetchall()
            return [lesson_response(connection, row) for row in rows]

    @router.post("/classes/{class_id}/lessons", status_code=201)
    def create_lesson(class_id: str, payload: LessonInput, user_id: UserId):
        with closing(connect_database()) as connection, connection:
            connection.execute("BEGIN IMMEDIATE")
            group = group_for(connection, class_id, user_id)
            if group["archived_at"] is not None:
                raise HTTPException(status_code=409, detail="Turma arquivada.")
            lesson_id = str(uuid.uuid4())
            connection.execute(
                """INSERT INTO pilates_lessons
                   (id, class_id, lesson_date, lesson_time, utc_offset_minutes, created_at)
                   VALUES (?, ?, ?, ?, ?, ?)""",
                (lesson_id, class_id, payload.lesson_date.isoformat(), payload.lesson_time,
                 payload.utc_offset_minutes, _now()),
            )
            lesson = lesson_for(connection, lesson_id, user_id)
            add_people(connection, lesson, payload.people, payload.historical_confirmed, user_id)
            return lesson_response(connection, lesson)

    @router.get("/lessons/{lesson_id}")
    def get_lesson(lesson_id: str, user_id: UserId):
        with closing(connect_database()) as connection:
            return lesson_response(connection, lesson_for(connection, lesson_id, user_id))

    @router.post("/lessons/{lesson_id}/people")
    def add_lesson_people(lesson_id: str, payload: PeopleInput, user_id: UserId):
        with closing(connect_database()) as connection, connection:
            connection.execute("BEGIN IMMEDIATE")
            lesson = lesson_for(connection, lesson_id, user_id)
            add_people(connection, lesson, payload.people, payload.historical_confirmed, user_id)
            return lesson_response(connection, lesson)

    @router.patch("/lessons/{lesson_id}/attendance/{attendance_id}")
    def update_attendance(lesson_id: str, attendance_id: str, payload: StatusInput, user_id: UserId):
        with closing(connect_database()) as connection, connection:
            connection.execute("BEGIN IMMEDIATE")
            lesson = lesson_for(connection, lesson_id, user_id)
            row = connection.execute(
                "SELECT status FROM pilates_attendance WHERE id = ? AND lesson_id = ?",
                (attendance_id, lesson_id),
            ).fetchone()
            if row is None:
                raise HTTPException(status_code=404, detail="Frequência não encontrada.")
            if lesson["archived_at"] is not None and row["status"] is None:
                raise HTTPException(status_code=409, detail="Turma arquivada: novos registros estão bloqueados.")
            if row["status"] != payload.status:
                now = _now()
                connection.execute(
                    "UPDATE pilates_attendance SET status = ?, updated_at = ? WHERE id = ?",
                    (payload.status, now, attendance_id),
                )
                connection.execute(
                    "INSERT INTO pilates_attendance_changes (attendance_id, status, recorded_at) VALUES (?, ?, ?)",
                    (attendance_id, payload.status, now),
                )
            return lesson_response(connection, lesson)

    @router.get("/lessons/{lesson_id}/attendance/{attendance_id}/changes")
    def attendance_changes(lesson_id: str, attendance_id: str, user_id: UserId):
        with closing(connect_database()) as connection:
            lesson_for(connection, lesson_id, user_id)
            if connection.execute(
                "SELECT 1 FROM pilates_attendance WHERE id = ? AND lesson_id = ?",
                (attendance_id, lesson_id),
            ).fetchone() is None:
                raise HTTPException(status_code=404, detail="Frequência não encontrada.")
            return [dict(row) for row in connection.execute(
                "SELECT status, recorded_at FROM pilates_attendance_changes WHERE attendance_id = ? ORDER BY id",
                (attendance_id,),
            ).fetchall()]

    @router.get("/attendance/history/{kind}/{person_id}")
    def person_history(kind: PersonKind, person_id: str, user_id: UserId):
        with closing(connect_database()) as connection:
            table = "pilates_participants" if kind == "participant" else "patients"
            if connection.execute(
                f"SELECT 1 FROM {table} WHERE id = ? AND owner_user_id = ?",
                (person_id, user_id),
            ).fetchone() is None:
                raise HTTPException(status_code=404, detail="Pessoa não encontrada.")
            rows = connection.execute(
                """SELECT a.id, a.kind, a.person_id, a.reference_name, a.status,
                          a.created_at, a.updated_at, l.id AS lesson_id, l.lesson_date,
                          l.lesson_time, l.utc_offset_minutes, c.id AS class_id,
                          c.name AS class_name, c.archived_at IS NOT NULL AS archived
                   FROM pilates_attendance a JOIN pilates_lessons l ON l.id = a.lesson_id
                   JOIN pilates_classes c ON c.id = l.class_id
                   WHERE a.kind = ? AND a.person_id = ? AND c.owner_user_id = ?
                   ORDER BY l.lesson_date DESC, l.lesson_time DESC, l.created_at DESC""",
                (kind, person_id, user_id),
            ).fetchall()
            return [dict(row) for row in rows]

    return router
