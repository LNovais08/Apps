"""Sessões clínicas (agenda e histórico), isoladas por profissional.

Não confundir com ``app.sessions``, que trata das sessões de login.
"""

import sqlite3
import uuid
from collections.abc import Callable
from contextlib import closing
from datetime import datetime, timedelta
from typing import Annotated, Literal

from fastapi import APIRouter, Depends, HTTPException, Response, status
from pydantic import BaseModel, ConfigDict, Field, field_validator

from app.patients import SUMMARY_COLUMNS, PatientSummary

SessionType = Literal["evaluation", "reevaluation", "treatment", "followUp"]
SessionStatus = Literal["scheduled", "inProgress", "completed", "cancelled", "noShow"]

_OPTIONAL_TEXT = {"room": 100, "notes": 10_000}
_COLUMNS = "id, patient_id, start_time, end_time, type, status, room, notes"


def create_appointments_table(connection: sqlite3.Connection) -> None:
    # Sem ON DELETE CASCADE em patient_id: o histórico clínico não pode sumir.
    connection.execute(
        """
        CREATE TABLE IF NOT EXISTS appointments (
            id TEXT PRIMARY KEY,
            owner_user_id INTEGER NOT NULL REFERENCES users (id) ON DELETE CASCADE,
            client_request_id TEXT NOT NULL,
            patient_id TEXT NOT NULL REFERENCES patients (id),
            start_time TEXT NOT NULL,
            end_time TEXT NOT NULL,
            type TEXT NOT NULL,
            status TEXT NOT NULL,
            room TEXT,
            notes TEXT,
            UNIQUE (owner_user_id, client_request_id)
        )
        """
    )


class _AppointmentInput(BaseModel):
    model_config = ConfigDict(extra="forbid")

    @field_validator("start_time", "end_time", check_fields=False)
    @classmethod
    def validate_local_time(cls, value: datetime | None) -> datetime:
        if value is None or value.tzinfo is not None:
            raise ValueError("Informe data e hora locais.")
        return value.replace(microsecond=0)

    @field_validator("type", "status", mode="before", check_fields=False)
    @classmethod
    def reject_null(cls, value: object) -> object:
        if value is None:
            raise ValueError("Campo obrigatório.")
        return value

    @field_validator(*_OPTIONAL_TEXT, check_fields=False)
    @classmethod
    def validate_optional_text(cls, value: str | None, info) -> str | None:
        normalized = (value or "").strip()
        if not normalized:
            return None
        limit = _OPTIONAL_TEXT[info.field_name]
        if len(normalized) > limit:
            raise ValueError(f"Use no máximo {limit} caracteres.")
        return normalized


class AppointmentCreate(_AppointmentInput):
    client_request_id: Annotated[
        str, Field(min_length=8, max_length=64, pattern=r"^[A-Za-z0-9-]+$")
    ]
    patient_id: str
    start_time: datetime
    end_time: datetime
    type: SessionType
    status: SessionStatus = "scheduled"
    room: str | None = None
    notes: str | None = None


class AppointmentUpdate(_AppointmentInput):
    """Atualização parcial; o paciente de uma sessão não pode ser trocado."""

    start_time: datetime | None = None
    end_time: datetime | None = None
    type: SessionType | None = None
    status: SessionStatus | None = None
    room: str | None = None
    notes: str | None = None


class AppointmentResponse(BaseModel):
    id: str
    patient: PatientSummary
    start_time: datetime
    end_time: datetime
    type: SessionType
    status: SessionStatus
    room: str | None
    notes: str | None


def _column_values(payload: _AppointmentInput, **dump_options) -> dict[str, object]:
    values = payload.model_dump(exclude={"client_request_id"}, **dump_options)
    for column in ("start_time", "end_time"):
        if column in values:
            values[column] = values[column].isoformat()
    return values


def _check_period(start: str, end: str) -> None:
    duration = datetime.fromisoformat(end) - datetime.fromisoformat(start)
    if not timedelta(0) < duration <= timedelta(hours=24):
        raise HTTPException(
            status_code=422,
            detail="O término deve ser depois do início, em até 24 horas.",
        )


def create_appointments_router(
    connect_database: Callable[[], sqlite3.Connection],
    current_user_id: Callable[..., int],
) -> APIRouter:
    router = APIRouter(prefix="/sessions", tags=["sessions"])
    UserId = Annotated[int, Depends(current_user_id)]

    def select(
        connection: sqlite3.Connection, user_id: int, **filters: str
    ) -> list[AppointmentResponse]:
        # Os nomes dos filtros são fixos no código, nunca vêm do cliente.
        condition = "".join(f" AND {column} = ?" for column in filters)
        rows = connection.execute(
            f"SELECT {_COLUMNS} FROM appointments WHERE owner_user_id = ?"
            f"{condition} ORDER BY start_time",
            (user_id, *filters.values()),
        ).fetchall()
        patients = {
            row["id"]: PatientSummary(**dict(row))
            for row in connection.execute(
                f"SELECT {SUMMARY_COLUMNS} FROM patients WHERE owner_user_id = ?",
                (user_id,),
            )
        }
        return [
            AppointmentResponse(**dict(row), patient=patients[row["patient_id"]])
            for row in rows
        ]

    def fetch(
        connection: sqlite3.Connection, appointment_id: str, user_id: int
    ) -> AppointmentResponse:
        found = select(connection, user_id, id=appointment_id)
        if not found:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND, detail="Sessão não encontrada."
            )
        return found[0]

    @router.get("", response_model=list[AppointmentResponse])
    def list_appointments(
        user_id: UserId, patient_id: str | None = None
    ) -> list[AppointmentResponse]:
        filters = {} if patient_id is None else {"patient_id": patient_id}
        with closing(connect_database()) as connection:
            return select(connection, user_id, **filters)

    @router.post(
        "", response_model=AppointmentResponse, status_code=status.HTTP_201_CREATED
    )
    def create_appointment(
        payload: AppointmentCreate, user_id: UserId, response: Response
    ) -> AppointmentResponse:
        new_id = str(uuid.uuid4())
        values = _column_values(payload)
        _check_period(values["start_time"], values["end_time"])
        columns = ", ".join(values)
        placeholders = ", ".join("?" for _ in values)
        updates = ", ".join(f"{column} = excluded.{column}" for column in values)
        with closing(connect_database()) as connection, connection:
            patient = connection.execute(
                "SELECT archived_at FROM patients "
                "WHERE id = ? AND owner_user_id = ?",
                (payload.patient_id, user_id),
            ).fetchone()
            if patient is None:
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail="Paciente não encontrado.",
                )
            if patient["archived_at"] is not None:
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail="Paciente arquivado. Restaure-o para agendar sessões.",
                )
            connection.execute(
                f"INSERT INTO appointments (id, owner_user_id, client_request_id, {columns}) "
                f"VALUES (?, ?, ?, {placeholders}) "
                "ON CONFLICT (owner_user_id, client_request_id) "
                f"DO UPDATE SET {updates}",
                (new_id, user_id, payload.client_request_id, *values.values()),
            )
            saved = select(
                connection, user_id, client_request_id=payload.client_request_id
            )[0]
            if saved.id != new_id:
                response.status_code = status.HTTP_200_OK
            return saved

    @router.patch("/{appointment_id}", response_model=AppointmentResponse)
    def update_appointment(
        appointment_id: str, payload: AppointmentUpdate, user_id: UserId
    ) -> AppointmentResponse:
        values = _column_values(payload, exclude_unset=True)
        with closing(connect_database()) as connection, connection:
            current = fetch(connection, appointment_id, user_id)
            _check_period(
                values.get("start_time", current.start_time.isoformat()),
                values.get("end_time", current.end_time.isoformat()),
            )
            if values:
                assignments = ", ".join(f"{column} = ?" for column in values)
                connection.execute(
                    f"UPDATE appointments SET {assignments} "
                    "WHERE id = ? AND owner_user_id = ?",
                    (*values.values(), appointment_id, user_id),
                )
            return fetch(connection, appointment_id, user_id)

    return router
