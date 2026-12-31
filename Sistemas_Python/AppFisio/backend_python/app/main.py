import hashlib
import hmac
import os
import re
import secrets
import sqlite3
from contextlib import closing
from pathlib import Path
from typing import Annotated

from fastapi import Depends, FastAPI, HTTPException, Request, Response, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from google.auth.exceptions import GoogleAuthError
from google.auth.transport.requests import Request as GoogleAuthRequest
from google.oauth2 import id_token as google_id_token
from pydantic import BaseModel, Field, field_validator

from app.appointments import create_appointments_router, create_appointments_table
from app.patients import create_patients_router, create_patients_table
from app.pilates_attendance import create_pilates_attendance_router, create_pilates_attendance_tables
from app.pilates_classes import create_pilates_classes_router, create_pilates_classes_tables
from app.pilates_participants import (
    create_pilates_participants_router,
    create_pilates_participants_table,
)
from app.sessions import (
    create_sessions_table,
    find_user_id,
    issue_token,
    revoke_token,
)

_SESSION_HEADER = "X-Session-Token"
_PASSWORD_ITERATIONS = 310_000
_DUMMY_SALT = bytes(16)
_DUMMY_PASSWORD_HASH = hashlib.pbkdf2_hmac(
    "sha256", b"invalid-password", _DUMMY_SALT, _PASSWORD_ITERATIONS
)
_EMAIL_PATTERN = re.compile(
    r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@"
    r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?"
    r"(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+$"
)


class RegisterRequest(BaseModel):
    name: Annotated[str, Field(min_length=1, max_length=150)]
    email: Annotated[str, Field(min_length=3, max_length=254)]
    crefito: Annotated[str, Field(min_length=1, max_length=80)]
    password: Annotated[str, Field(min_length=6, max_length=128)]

    @field_validator("name", "crefito")
    @classmethod
    def strip_required_text(cls, value: str) -> str:
        normalized = value.strip()
        if not normalized:
            raise ValueError("Este campo e obrigatorio.")
        return normalized

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        normalized = value.strip().lower()
        if len(normalized) > 254 or not _EMAIL_PATTERN.fullmatch(normalized):
            raise ValueError("Informe um e-mail valido.")
        return normalized


class LoginRequest(BaseModel):
    email: Annotated[str, Field(min_length=3, max_length=254)]
    password: Annotated[str, Field(min_length=1, max_length=128)]

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        normalized = value.strip().lower()
        if len(normalized) > 254 or not _EMAIL_PATTERN.fullmatch(normalized):
            raise ValueError("Informe um e-mail valido.")
        return normalized


class GoogleLoginRequest(BaseModel):
    id_token: Annotated[str, Field(min_length=1, max_length=8192)]
    crefito: Annotated[str | None, Field(max_length=80)] = None

    @field_validator("crefito")
    @classmethod
    def normalize_crefito(cls, value: str | None) -> str | None:
        if value is None:
            return None
        normalized = value.strip()
        return normalized or None


class PasswordResetRequest(BaseModel):
    email: Annotated[str, Field(min_length=3, max_length=254)]

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        normalized = value.strip().lower()
        if len(normalized) > 254 or not _EMAIL_PATTERN.fullmatch(normalized):
            raise ValueError("Informe um e-mail valido.")
        return normalized


class UserResponse(BaseModel):
    id: int
    name: str
    email: str
    crefito: str


class GoogleLoginResponse(BaseModel):
    requires_crefito: bool = False
    user: UserResponse | None = None


def _password_hash(password: str, salt: bytes) -> bytes:
    return hashlib.pbkdf2_hmac(
        "sha256", password.encode("utf-8"), salt, _PASSWORD_ITERATIONS
    )


def create_app(
    database_path: str | Path | None = None,
    *,
    google_client_id: str | None = None,
) -> FastAPI:
    if database_path is None:
        configured_path = os.environ.get("APPFISIO_DATABASE_PATH")
        database_path = (
            Path(configured_path)
            if configured_path
            else Path(__file__).resolve().parent.parent / "appfisio.db"
        )
    db_path = Path(database_path)
    google_audience = (
        os.environ.get("GOOGLE_OAUTH_CLIENT_ID", "").strip()
        if google_client_id is None
        else google_client_id.strip()
    )

    application = FastAPI(title="AppFisio API", version="1.0.0")
    application.add_middleware(
        CORSMiddleware,
        allow_origin_regex=r"https?://(localhost|127\.0\.0\.1)(:\d+)?",
        allow_credentials=False,
        allow_methods=["GET", "POST", "PATCH", "DELETE", "OPTIONS"],
        allow_headers=["Content-Type", "Authorization"],
        expose_headers=[_SESSION_HEADER],
    )

    @application.middleware("http")
    async def disable_caching_of_private_data(request: Request, call_next):
        response = await call_next(request)
        if request.url.path.startswith(("/auth", "/patients", "/sessions", "/pilates")):
            response.headers["Cache-Control"] = "no-store"
        return response

    def connect_database() -> sqlite3.Connection:
        db_path.parent.mkdir(parents=True, exist_ok=True)
        connection = sqlite3.connect(db_path)
        connection.row_factory = sqlite3.Row
        connection.execute("PRAGMA foreign_keys = ON")
        connection.execute(
            """
            CREATE TABLE IF NOT EXISTS users (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT NOT NULL,
                email TEXT NOT NULL UNIQUE COLLATE NOCASE,
                crefito TEXT NOT NULL,
                password_salt TEXT NOT NULL,
                password_hash TEXT NOT NULL
            )
            """
        )
        columns = {
            row["name"] for row in connection.execute("PRAGMA table_info(users)")
        }
        if "google_subject" not in columns:
            connection.execute("ALTER TABLE users ADD COLUMN google_subject TEXT")
        connection.execute(
            """
            CREATE UNIQUE INDEX IF NOT EXISTS idx_users_google_subject
            ON users (google_subject)
            WHERE google_subject IS NOT NULL
            """
        )
        create_sessions_table(connection)
        create_patients_table(connection)
        create_appointments_table(connection)
        create_pilates_participants_table(connection)
        create_pilates_classes_tables(connection)
        create_pilates_attendance_tables(connection)
        connection.commit()
        return connection

    bearer = HTTPBearer(auto_error=False)
    Credentials = Annotated[HTTPAuthorizationCredentials | None, Depends(bearer)]

    def current_user_id(credentials: Credentials) -> int:
        user_id = None
        if credentials is not None:
            with closing(connect_database()) as connection:
                user_id = find_user_id(connection, credentials.credentials)
        if user_id is None:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Sessão inválida ou expirada. Entre novamente.",
                headers={"WWW-Authenticate": "Bearer"},
            )
        return user_id

    def start_session(response: Response, user_id: int) -> None:
        with closing(connect_database()) as connection, connection:
            response.headers[_SESSION_HEADER] = issue_token(connection, user_id)

    application.include_router(
        create_patients_router(connect_database, current_user_id)
    )
    application.include_router(
        create_appointments_router(connect_database, current_user_id)
    )
    application.include_router(
        create_pilates_participants_router(connect_database, current_user_id)
    )
    application.include_router(
        create_pilates_classes_router(connect_database, current_user_id)
    )
    application.include_router(
        create_pilates_attendance_router(connect_database, current_user_id)
    )

    @application.get("/")
    def read_root() -> dict[str, str]:
        return {"name": "AppFisio API", "status": "online"}

    @application.get("/health")
    def health_check() -> dict[str, str]:
        return {"status": "ok"}

    @application.post(
        "/auth/register",
        response_model=UserResponse,
        status_code=status.HTTP_201_CREATED,
    )
    def register(payload: RegisterRequest, response: Response) -> UserResponse:
        salt = secrets.token_bytes(16)
        try:
            with closing(connect_database()) as connection:
                with connection:
                    cursor = connection.execute(
                        """
                        INSERT INTO users (name, email, crefito, password_salt, password_hash)
                        VALUES (?, ?, ?, ?, ?)
                        """,
                        (
                            payload.name,
                            payload.email,
                            payload.crefito,
                            salt.hex(),
                            _password_hash(payload.password, salt).hex(),
                        ),
                    )
                    user_id = cursor.lastrowid
        except sqlite3.IntegrityError:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Ja existe uma conta com este e-mail.",
            ) from None

        start_session(response, user_id)
        return UserResponse(
            id=user_id,
            name=payload.name,
            email=payload.email,
            crefito=payload.crefito,
        )

    @application.post("/auth/login", response_model=UserResponse)
    def login(payload: LoginRequest, response: Response) -> UserResponse:
        with closing(connect_database()) as connection:
            row = connection.execute(
                "SELECT id, name, email, crefito, password_salt, password_hash "
                "FROM users WHERE email = ?",
                (payload.email,),
            ).fetchone()

        salt = bytes.fromhex(row["password_salt"]) if row else _DUMMY_SALT
        expected_hash = (
            bytes.fromhex(row["password_hash"]) if row else _DUMMY_PASSWORD_HASH
        )
        password_matches = hmac.compare_digest(
            _password_hash(payload.password, salt), expected_hash
        )
        if row is None or not password_matches:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="E-mail ou senha invalidos.",
            )

        start_session(response, row["id"])
        return UserResponse(
            id=row["id"],
            name=row["name"],
            email=row["email"],
            crefito=row["crefito"],
        )

    @application.post("/auth/logout", status_code=status.HTTP_204_NO_CONTENT)
    def logout(credentials: Credentials) -> None:
        if credentials is not None:
            with closing(connect_database()) as connection, connection:
                revoke_token(connection, credentials.credentials)

    @application.post("/auth/google", response_model=GoogleLoginResponse)
    def google_login(
        payload: GoogleLoginRequest, response: Response
    ) -> GoogleLoginResponse:
        result = authenticate_google(payload)
        if result.user is not None:
            start_session(response, result.user.id)
        return result

    def authenticate_google(payload: GoogleLoginRequest) -> GoogleLoginResponse:
        if not google_audience:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail=(
                    "Login Google não configurado. Defina GOOGLE_OAUTH_CLIENT_ID "
                    "com o Web Client ID do Google."
                ),
            )

        try:
            claims = google_id_token.verify_oauth2_token(
                payload.id_token,
                GoogleAuthRequest(),
                google_audience,
            )
        except ValueError:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Token Google inválido ou expirado.",
            ) from None
        except GoogleAuthError:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="Não foi possível verificar o token Google. Tente novamente.",
            ) from None

        subject = claims.get("sub")
        email = claims.get("email")
        if (
            not isinstance(subject, str)
            or not subject
            or not isinstance(email, str)
            or claims.get("email_verified") is not True
        ):
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="A conta Google não forneceu um e-mail verificado.",
            )

        normalized_email = email.strip().lower()
        if not _EMAIL_PATTERN.fullmatch(normalized_email):
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="A conta Google retornou um e-mail inválido.",
            )

        display_name = claims.get("name")
        name = (
            display_name.strip()
            if isinstance(display_name, str) and display_name.strip()
            else normalized_email.split("@", maxsplit=1)[0]
        )

        try:
            with closing(connect_database()) as connection:
                with connection:
                    row = connection.execute(
                        """
                        SELECT id, name, email, crefito, google_subject
                        FROM users WHERE google_subject = ?
                        """,
                        (subject,),
                    ).fetchone()
                    if row is not None:
                        return GoogleLoginResponse(
                            user=UserResponse(
                                id=row["id"],
                                name=row["name"],
                                email=row["email"],
                                crefito=row["crefito"],
                            )
                        )

                    row = connection.execute(
                        """
                        SELECT id, name, email, crefito, google_subject
                        FROM users WHERE email = ?
                        """,
                        (normalized_email,),
                    ).fetchone()
                    if row is not None:
                        if row["google_subject"] is not None:
                            raise HTTPException(
                                status_code=status.HTTP_409_CONFLICT,
                                detail=(
                                    "Este e-mail já está vinculado a outra conta Google."
                                ),
                            )
                        connection.execute(
                            "UPDATE users SET google_subject = ? WHERE id = ?",
                            (subject, row["id"]),
                        )
                        return GoogleLoginResponse(
                            user=UserResponse(
                                id=row["id"],
                                name=row["name"],
                                email=row["email"],
                                crefito=row["crefito"],
                            )
                        )

                    if payload.crefito is None:
                        return GoogleLoginResponse(requires_crefito=True)

                    salt = secrets.token_bytes(16)
                    random_password = secrets.token_urlsafe(64)
                    cursor = connection.execute(
                        """
                        INSERT INTO users (
                            name, email, crefito, password_salt, password_hash,
                            google_subject
                        ) VALUES (?, ?, ?, ?, ?, ?)
                        """,
                        (
                            name,
                            normalized_email,
                            payload.crefito,
                            salt.hex(),
                            _password_hash(random_password, salt).hex(),
                            subject,
                        ),
                    )
                    user = UserResponse(
                        id=cursor.lastrowid,
                        name=name,
                        email=normalized_email,
                        crefito=payload.crefito,
                    )
                    return GoogleLoginResponse(user=user)
        except sqlite3.IntegrityError:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Esta conta Google já está vinculada a outro usuário.",
            ) from None

    @application.post("/auth/password-reset", status_code=status.HTTP_501_NOT_IMPLEMENTED)
    def request_password_reset(payload: PasswordResetRequest) -> None:
        raise HTTPException(
            status_code=status.HTTP_501_NOT_IMPLEMENTED,
            detail=(
                "A recuperacao de senha ainda nao esta configurada. "
                "Configure um servico de e-mail para habilita-la."
            ),
        )

    return application


app = create_app()
