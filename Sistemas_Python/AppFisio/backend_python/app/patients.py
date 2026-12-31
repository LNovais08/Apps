"""Cadastro e prontuário de pacientes, isolados por profissional."""

import re
import sqlite3
import uuid
from collections.abc import Callable
from contextlib import closing
from datetime import date, datetime
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Response, status
from pydantic import BaseModel, ConfigDict, Field, ValidationInfo, field_validator

_EMAIL_PATTERN = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
_REQUIRED_TEXT = {"name": 150, "specialty": 100}
_OPTIONAL_TEXT = {"phone": 30, "email": 254, "address": 300, "notes": 10_000}
SUMMARY_COLUMNS = (
    "id, name, specialty, phone, email, birth_date, avatar_color, "
    "archived_at IS NOT NULL AS archived, "
    "(SELECT MAX(start_time) FROM appointments "
    "WHERE appointments.patient_id = patients.id "
    "AND appointments.status = 'completed') AS last_session"
)
_DETAIL_COLUMNS = f"{SUMMARY_COLUMNS}, address, notes"
_ARCHIVED_MESSAGE = "Paciente arquivado. Restaure-o para fazer alterações."


def create_patients_table(connection: sqlite3.Connection) -> None:
    connection.execute(
        """
        CREATE TABLE IF NOT EXISTS patients (
            id TEXT PRIMARY KEY,
            owner_user_id INTEGER NOT NULL REFERENCES users (id) ON DELETE CASCADE,
            client_request_id TEXT NOT NULL,
            name TEXT NOT NULL,
            specialty TEXT NOT NULL,
            phone TEXT,
            email TEXT,
            birth_date TEXT,
            address TEXT,
            notes TEXT,
            avatar_color INTEGER NOT NULL,
            archived_at TEXT,
            UNIQUE (owner_user_id, client_request_id)
        )
        """
    )
    columns = {
        row["name"] for row in connection.execute("PRAGMA table_info(patients)")
    }
    if "archived_at" not in columns:
        connection.execute("ALTER TABLE patients ADD COLUMN archived_at TEXT")


class _PatientInput(BaseModel):
    model_config = ConfigDict(extra="forbid")

    @field_validator(*_REQUIRED_TEXT, check_fields=False)
    @classmethod
    def validate_required_text(cls, value: str | None, info: ValidationInfo) -> str:
        normalized = (value or "").strip()
        if not normalized:
            raise ValueError("Nome e especialidade são obrigatórios.")
        limit = _REQUIRED_TEXT[info.field_name]
        if len(normalized) > limit:
            raise ValueError(f"Use no máximo {limit} caracteres.")
        return normalized

    @field_validator(*_OPTIONAL_TEXT, check_fields=False)
    @classmethod
    def validate_optional_text(
        cls, value: str | None, info: ValidationInfo
    ) -> str | None:
        normalized = (value or "").strip()
        if not normalized:
            return None
        limit = _OPTIONAL_TEXT[info.field_name]
        if len(normalized) > limit:
            raise ValueError(f"Use no máximo {limit} caracteres.")
        if info.field_name == "email" and not _EMAIL_PATTERN.fullmatch(normalized):
            raise ValueError("Informe um e-mail válido.")
        return normalized

    @field_validator("birth_date", check_fields=False)
    @classmethod
    def validate_birth_date(cls, value: date | None) -> date | None:
        if value is not None and not date(1900, 1, 1) <= value <= date.today():
            raise ValueError("Data de nascimento inválida.")
        return value

    @field_validator("avatar_color", check_fields=False)
    @classmethod
    def validate_avatar_color(cls, value: int | None) -> int:
        if value is None or not 0 <= value <= 0xFFFFFFFF:
            raise ValueError("Cor inválida.")
        return value


class PatientCreate(_PatientInput):
    client_request_id: Annotated[
        str, Field(min_length=8, max_length=64, pattern=r"^[A-Za-z0-9-]+$")
    ]
    name: str
    specialty: str
    phone: str | None = None
    email: str | None = None
    birth_date: date | None = None
    address: str | None = None
    notes: str | None = None
    avatar_color: int


class PatientUpdate(_PatientInput):
    """Atualização parcial: somente os campos enviados são alterados."""

    name: str | None = None
    specialty: str | None = None
    phone: str | None = None
    email: str | None = None
    birth_date: date | None = None
    address: str | None = None
    notes: str | None = None
    avatar_color: int | None = None


class PatientSummary(BaseModel):
    id: str
    name: str
    specialty: str
    phone: str | None
    email: str | None
    birth_date: date | None
    avatar_color: int
    archived: bool
    last_session: datetime | None


class PatientDetail(PatientSummary):
    address: str | None
    notes: str | None


def _not_found() -> HTTPException:
    return HTTPException(
        status_code=status.HTTP_404_NOT_FOUND, detail="Paciente não encontrado."
    )


def _column_values(payload: _PatientInput, **dump_options) -> dict[str, object]:
    values = payload.model_dump(exclude={"client_request_id"}, **dump_options)
    if values.get("birth_date") is not None:
        values["birth_date"] = values["birth_date"].isoformat()
    return values


def create_patients_router(
    connect_database: Callable[[], sqlite3.Connection],
    current_user_id: Callable[..., int],
) -> APIRouter:
    router = APIRouter(prefix="/patients", tags=["patients"])
    UserId = Annotated[int, Depends(current_user_id)]

    def fetch(
        connection: sqlite3.Connection, patient_id: str, user_id: int
    ) -> PatientDetail:
        row = connection.execute(
            f"SELECT {_DETAIL_COLUMNS} FROM patients "
            "WHERE id = ? AND owner_user_id = ?",
            (patient_id, user_id),
        ).fetchone()
        if row is None:
            raise _not_found()
        return PatientDetail(**dict(row))

    @router.get("", response_model=list[PatientSummary])
    def list_patients(
        user_id: UserId, archived: bool = False
    ) -> list[PatientSummary]:
        with closing(connect_database()) as connection:
            rows = connection.execute(
                f"SELECT {SUMMARY_COLUMNS} FROM patients "
                "WHERE owner_user_id = ? AND (archived_at IS NOT NULL) = ? "
                "ORDER BY rowid DESC",
                (user_id, archived),
            ).fetchall()
        return [PatientSummary(**dict(row)) for row in rows]

    @router.get("/{patient_id}", response_model=PatientDetail)
    def get_patient(patient_id: str, user_id: UserId) -> PatientDetail:
        with closing(connect_database()) as connection:
            return fetch(connection, patient_id, user_id)

    @router.post(
        "", response_model=PatientDetail, status_code=status.HTTP_201_CREATED
    )
    def create_patient(
        payload: PatientCreate, user_id: UserId, response: Response
    ) -> PatientDetail:
        new_id = str(uuid.uuid4())
        values = _column_values(payload)
        columns = ", ".join(values)
        placeholders = ", ".join("?" for _ in values)
        # Repetir o mesmo envio atualiza o registro em vez de duplicá-lo.
        updates = ", ".join(f"{column} = excluded.{column}" for column in values)
        with closing(connect_database()) as connection, connection:
            connection.execute(
                f"INSERT INTO patients (id, owner_user_id, client_request_id, {columns}) "
                f"VALUES (?, ?, ?, {placeholders}) "
                "ON CONFLICT (owner_user_id, client_request_id) "
                f"DO UPDATE SET {updates}",
                (new_id, user_id, payload.client_request_id, *values.values()),
            )
            patient_id = connection.execute(
                "SELECT id FROM patients "
                "WHERE owner_user_id = ? AND client_request_id = ?",
                (user_id, payload.client_request_id),
            ).fetchone()["id"]
            if patient_id != new_id:
                response.status_code = status.HTTP_200_OK
            return fetch(connection, patient_id, user_id)

    @router.patch("/{patient_id}", response_model=PatientDetail)
    def update_patient(
        patient_id: str, payload: PatientUpdate, user_id: UserId
    ) -> PatientDetail:
        # Os nomes das colunas vêm dos campos declarados no modelo (extra="forbid").
        values = _column_values(payload, exclude_unset=True)
        with closing(connect_database()) as connection, connection:
            if values:
                assignments = ", ".join(f"{column} = ?" for column in values)
                connection.execute(
                    f"UPDATE patients SET {assignments} "
                    "WHERE id = ? AND owner_user_id = ? AND archived_at IS NULL",
                    (*values.values(), patient_id, user_id),
                )
            patient = fetch(connection, patient_id, user_id)
            if patient.archived:
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT, detail=_ARCHIVED_MESSAGE
                )
            return patient

    @router.delete("/{patient_id}", status_code=status.HTTP_204_NO_CONTENT)
    def archive_patient(patient_id: str, user_id: UserId) -> None:
        """Arquiva sem apagar o prontuário nem o histórico de sessões."""
        with closing(connect_database()) as connection, connection:
            cursor = connection.execute(
                "UPDATE patients SET archived_at = COALESCE(archived_at, ?) "
                "WHERE id = ? AND owner_user_id = ?",
                (datetime.now().isoformat(timespec="seconds"), patient_id, user_id),
            )
            if cursor.rowcount == 0:
                raise _not_found()

    @router.post("/{patient_id}/restore", response_model=PatientDetail)
    def restore_patient(patient_id: str, user_id: UserId) -> PatientDetail:
        with closing(connect_database()) as connection, connection:
            connection.execute(
                "UPDATE patients SET archived_at = NULL "
                "WHERE id = ? AND owner_user_id = ?",
                (patient_id, user_id),
            )
            return fetch(connection, patient_id, user_id)

    return router
