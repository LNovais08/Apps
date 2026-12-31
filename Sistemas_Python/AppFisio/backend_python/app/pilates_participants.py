"""Participantes de Pilates independentes dos pacientes de fisioterapia."""

import re
import sqlite3
import uuid
from collections.abc import Callable
from contextlib import closing
from datetime import date
from typing import Annotated, Literal

from fastapi import APIRouter, Depends, HTTPException, Response, status
from pydantic import BaseModel, ConfigDict, Field, ValidationInfo, field_validator

_LIMITS = {"name": 150, "email": 254, "phone": 30, "class_name": 100, "plan": 100}
_EMAIL = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
_COLUMNS = "id, name, email, phone, class_name, plan, status, avatar_color, join_date"


def create_pilates_participants_table(connection: sqlite3.Connection) -> None:
    connection.execute(
        """
        CREATE TABLE IF NOT EXISTS pilates_participants (
            id TEXT PRIMARY KEY,
            owner_user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
            client_request_id TEXT NOT NULL,
            name TEXT NOT NULL,
            email TEXT NOT NULL,
            phone TEXT NOT NULL,
            class_name TEXT NOT NULL,
            plan TEXT NOT NULL,
            status TEXT NOT NULL,
            avatar_color INTEGER NOT NULL,
            join_date TEXT NOT NULL,
            UNIQUE(owner_user_id, client_request_id)
        )
        """
    )


class ParticipantFields(BaseModel):
    model_config = ConfigDict(extra="forbid")

    @field_validator(*_LIMITS, check_fields=False)
    @classmethod
    def validate_text(cls, value: str | None, info: ValidationInfo) -> str:
        if value is None:
            raise ValueError("Campo obrigatório.")
        value = value.strip()
        if not value and info.field_name != "class_name":
            raise ValueError("Campo obrigatório.")
        if len(value) > _LIMITS[info.field_name]:
            raise ValueError(f"Use no máximo {_LIMITS[info.field_name]} caracteres.")
        if info.field_name == "email" and not _EMAIL.fullmatch(value):
            raise ValueError("Informe um e-mail válido.")
        return value

    @field_validator("status", "avatar_color", check_fields=False)
    @classmethod
    def reject_null(cls, value):
        if value is None:
            raise ValueError("Campo obrigatório.")
        return value


ParticipantStatus = Literal["active", "inactive", "pending"]


class ParticipantCreate(ParticipantFields):
    client_request_id: Annotated[
        str, Field(min_length=8, max_length=64, pattern=r"^[A-Za-z0-9-]+$")
    ]
    name: str
    email: str
    phone: str
    class_name: str = ""
    plan: str
    status: ParticipantStatus
    avatar_color: Annotated[int, Field(ge=0, le=0xFFFFFFFF)]


class ParticipantUpdate(ParticipantFields):
    name: str | None = None
    email: str | None = None
    phone: str | None = None
    class_name: str | None = None
    plan: str | None = None
    status: ParticipantStatus | None = None
    avatar_color: Annotated[int | None, Field(ge=0, le=0xFFFFFFFF)] = None


class ParticipantResponse(BaseModel):
    id: str
    name: str
    email: str
    phone: str
    class_name: str
    plan: str
    status: ParticipantStatus
    avatar_color: int
    join_date: date


def create_pilates_participants_router(
    connect_database: Callable[[], sqlite3.Connection],
    current_user_id: Callable[..., int],
) -> APIRouter:
    router = APIRouter(prefix="/pilates/participants", tags=["pilates"])
    UserId = Annotated[int, Depends(current_user_id)]

    def fetch(connection: sqlite3.Connection, participant_id: str, user_id: int):
        row = connection.execute(
            f"SELECT {_COLUMNS} FROM pilates_participants "
            "WHERE id = ? AND owner_user_id = ?",
            (participant_id, user_id),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Participante não encontrado.")
        return ParticipantResponse(**dict(row))

    @router.get("", response_model=list[ParticipantResponse])
    def list_participants(user_id: UserId):
        with closing(connect_database()) as connection:
            rows = connection.execute(
                f"SELECT {_COLUMNS} FROM pilates_participants "
                "WHERE owner_user_id = ? ORDER BY rowid DESC",
                (user_id,),
            ).fetchall()
        return [ParticipantResponse(**dict(row)) for row in rows]

    @router.get("/{participant_id}", response_model=ParticipantResponse)
    def get_participant(participant_id: str, user_id: UserId):
        with closing(connect_database()) as connection:
            return fetch(connection, participant_id, user_id)

    @router.post("", response_model=ParticipantResponse, status_code=201)
    def create_participant(payload: ParticipantCreate, user_id: UserId, response: Response):
        new_id = str(uuid.uuid4())
        values = payload.model_dump(exclude={"client_request_id"})
        with closing(connect_database()) as connection, connection:
            connection.execute(
                "INSERT INTO pilates_participants "
                "(id, owner_user_id, client_request_id, name, email, phone, class_name, "
                "plan, status, avatar_color, join_date) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) "
                "ON CONFLICT(owner_user_id, client_request_id) DO NOTHING",
                (new_id, user_id, payload.client_request_id, *values.values(), date.today().isoformat()),
            )
            row = connection.execute(
                "SELECT id FROM pilates_participants WHERE owner_user_id = ? AND client_request_id = ?",
                (user_id, payload.client_request_id),
            ).fetchone()
            if row["id"] != new_id:
                response.status_code = status.HTTP_200_OK
            return fetch(connection, row["id"], user_id)

    @router.patch("/{participant_id}", response_model=ParticipantResponse)
    def update_participant(participant_id: str, payload: ParticipantUpdate, user_id: UserId):
        values = payload.model_dump(exclude_unset=True)
        with closing(connect_database()) as connection, connection:
            if values:
                assignments = ", ".join(f"{key} = ?" for key in values)
                connection.execute(
                    f"UPDATE pilates_participants SET {assignments} "
                    "WHERE id = ? AND owner_user_id = ?",
                    (*values.values(), participant_id, user_id),
                )
            return fetch(connection, participant_id, user_id)

    return router
