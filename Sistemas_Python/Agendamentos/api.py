import os
import secrets
import sqlite3
from contextlib import asynccontextmanager
from pathlib import Path
from typing import Any

from fastapi import Depends, FastAPI, Header, HTTPException, status
from pydantic import BaseModel, Field
from dotenv import load_dotenv
from firebase_admin import auth
from firebase_admin.exceptions import FirebaseError

load_dotenv(Path(__file__).with_name(".env"))

from database import ensure_schema, registrar_dispositivo
from notification_service import _firebase_app, enviar_notificacoes_do_dia
from scheduler import iniciar_agendador, parar_agendador


@asynccontextmanager
async def lifespan(_app: FastAPI):
    ensure_schema()
    iniciar_agendador()
    yield
    parar_agendador()


app = FastAPI(
    title="API do Meu Consultório",
    description="Autenticação administrativa, dispositivos e notificações da clínica.",
    version="1.1.0",
    lifespan=lifespan,
)


class DispositivoInput(BaseModel):
    fid: str = Field(min_length=10, max_length=256)
    fcm_token: str = Field(min_length=20, max_length=4096)
    nome: str | None = Field(default=None, max_length=100)


def validar_dispositivo(
    x_api_key: str | None = Header(default=None, alias="X-API-Key"),
    authorization: str | None = Header(default=None, alias="Authorization"),
):
    """Aceita uma chave de integração confiável ou um ID Token Firebase válido."""
    api_key_configurada = os.getenv("API_KEY")

    if (
        api_key_configurada
        and x_api_key
        and secrets.compare_digest(x_api_key, api_key_configurada)
    ):
        return

    esquema, _, id_token = (authorization or "").partition(" ")

    if esquema.lower() != "bearer" or not id_token:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Autenticação necessária.",
        )

    try:
        auth.verify_id_token(
            id_token,
            app=_firebase_app(),
            check_revoked=True,
        )
    except Exception as erro:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Token Firebase inválido ou revogado.",
        ) from erro



def exigir_administradora(
    authorization: str | None = Header(default=None, alias="Authorization"),
) -> dict[str, Any]:
    esquema, _, id_token = (authorization or "").partition(" ")
    if esquema.lower() != "bearer" or not id_token:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Autenticação necessária.",
            headers={"WWW-Authenticate": "Bearer"},
        )

    try:
        claims = auth.verify_id_token(
            id_token,
            app=_firebase_app(),
            check_revoked=True,
        )
    except (auth.InvalidIdTokenError, auth.UserDisabledError) as erro:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Sessão Firebase inválida ou expirada.",
            headers={"WWW-Authenticate": "Bearer"},
        ) from erro
    except FirebaseError as erro:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Não foi possível validar a sessão Firebase.",
        ) from erro

    if claims.get("role") != "admin":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="A conta não possui permissão de administradora.",
        )
    return claims


@app.get("/health")
def health_check():
    return {"status": "ok"}


@app.get("/auth/me")
def consultar_sessao(claims: dict[str, Any] = Depends(exigir_administradora)):
    return {
        "uid": claims["uid"],
        "email": claims.get("email"),
        "role": claims["role"],
    }


@app.post("/auth/logout")
def encerrar_sessao(claims: dict[str, Any] = Depends(exigir_administradora)):
    try:
        auth.revoke_refresh_tokens(claims["uid"], app=_firebase_app())
    except FirebaseError as erro:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Não foi possível revogar a sessão no Firebase.",
        ) from erro
    return {"encerrada": True}


@app.post("/devices", dependencies=[Depends(validar_dispositivo)], status_code=status.HTTP_201_CREATED)
def registrar_dispositivo_mobile(dispositivo: DispositivoInput):
    fid = dispositivo.fid.strip()
    fcm_token = dispositivo.fcm_token.strip()
    if not fid or not fcm_token:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="O FID e o token FCM não podem estar vazios.",
        )
    try:
        registrar_dispositivo(fcm_token, fid, dispositivo.nome)
    except sqlite3.IntegrityError as erro:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Este token FCM já está associado a outro dispositivo.",
        ) from erro
    return {"registrado": True}


@app.post("/notifications/send-today", dependencies=[Depends(exigir_administradora)])
def enviar_agora():
    """Dispara notificações pendentes de hoje para uma sessão administradora."""
    try:
        return enviar_notificacoes_do_dia()
    except Exception as erro:
        raise HTTPException(status_code=502, detail="Não foi possível enviar as notificações. Verifique a configuração do Firebase.") from erro
