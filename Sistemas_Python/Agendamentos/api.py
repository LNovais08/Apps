import os
import secrets
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import Depends, FastAPI, Header, HTTPException, status
from pydantic import BaseModel, Field
from dotenv import load_dotenv
from firebase_admin import auth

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
    title="API de notificações da clínica",
    description="Registra dispositivos mobile e envia um push para cada consulta ativa do dia.",
    version="1.0.0",
    lifespan=lifespan,
)


class DispositivoInput(BaseModel):
    fid: str = Field(min_length=10, max_length=256)
    nome: str | None = Field(default=None, max_length=100)


def validar_api_key(x_api_key: str | None = Header(default=None, alias="X-API-Key")):
    api_key_configurada = os.getenv("API_KEY")
    if not api_key_configurada:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Configure a variável API_KEY no servidor antes de usar este endpoint.",
        )
    if not x_api_key or not secrets.compare_digest(x_api_key, api_key_configurada):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Chave de API inválida.")


def validar_dispositivo(
    x_api_key: str | None = Header(default=None, alias="X-API-Key"),
    authorization: str | None = Header(default=None, alias="Authorization"),
):
    """Aceita a chave administrativa ou um ID Token Firebase anônimo do app."""
    api_key_configurada = os.getenv("API_KEY")
    if api_key_configurada and x_api_key and secrets.compare_digest(x_api_key, api_key_configurada):
        return

    esquema, _, id_token = (authorization or "").partition(" ")
    if esquema.lower() != "bearer" or not id_token:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Autenticação necessária.")

    try:
        claims = auth.verify_id_token(id_token, app=_firebase_app())
    except Exception as erro:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token Firebase inválido.") from erro

    provedor = claims.get("firebase", {}).get("sign_in_provider")
    if provedor != "anonymous":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Somente dispositivos do app podem ser registrados.")


@app.get("/health")
def health_check():
    return {"status": "ok"}


@app.post("/devices", dependencies=[Depends(validar_dispositivo)], status_code=status.HTTP_201_CREATED)
def registrar_dispositivo_mobile(dispositivo: DispositivoInput):
    fid = dispositivo.fid.strip()
    if not fid:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="O FID não pode estar vazio.")
    registrar_dispositivo(fid, dispositivo.nome)
    return {"registrado": True}


@app.post("/notifications/send-today", dependencies=[Depends(validar_api_key)])
def enviar_agora():
    """Disparo manual para testar ou reenviar notificações pendentes de hoje."""
    try:
        return enviar_notificacoes_do_dia()
    except Exception as erro:
        raise HTTPException(status_code=502, detail="Não foi possível enviar as notificações. Verifique a configuração do Firebase.") from erro
