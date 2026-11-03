import logging
import os
from datetime import date, datetime
from pathlib import Path
from zoneinfo import ZoneInfo

import firebase_admin
from firebase_admin import credentials, messaging

from database import (
    buscar_consultas_do_dia,
    buscar_dispositivos,
    marcar_notificacao_enviada,
    notificacao_ja_enviada,
)

logger = logging.getLogger(__name__)


def _firebase_app():
    try:
        return firebase_admin.get_app()
    except ValueError:
        service_account_path = os.getenv("FIREBASE_SERVICE_ACCOUNT")
        if service_account_path:
            credential = credentials.Certificate(Path(service_account_path))
            return firebase_admin.initialize_app(credential)
        return firebase_admin.initialize_app(credentials.ApplicationDefault())


def enviar_notificacoes_do_dia(data_consulta: date | None = None) -> dict:
    """Envia um push por consulta ativa de hoje para cada dispositivo registrado.

    O conteúdo visível não inclui o nome do paciente, evitando expor dados de saúde
    na tela bloqueada. O ID da consulta vai no payload para o app abrir seus detalhes.
    """
    timezone = ZoneInfo(os.getenv("TIMEZONE", "America/Sao_Paulo"))
    hoje = data_consulta or datetime.now(timezone).date()
    consultas = buscar_consultas_do_dia(hoje.isoformat())
    fids = [registro[0] for registro in buscar_dispositivos()]

    resultado = {"data": hoje.isoformat(), "consultas": len(consultas), "dispositivos": len(fids), "enviadas": 0, "falhas": 0, "ignoradas": 0}
    if not consultas or not fids:
        return resultado

    app = _firebase_app()
    for consulta_id, data, horario, _status, _nome in consultas:
        for fid in fids:
            if notificacao_ja_enviada(consulta_id, fid, hoje):
                resultado["ignoradas"] += 1
                continue
            message = messaging.Message(
                notification=messaging.Notification(
                    title="Consulta agendada para hoje",
                    body=f"Você tem uma consulta às {horario}.",
                ),
                data={"consulta_id": str(consulta_id), "data_consulta": data},
                fid=fid,
            )
            try:
                messaging.send(message, app=app)
                marcar_notificacao_enviada(consulta_id, fid, hoje)
                resultado["enviadas"] += 1
            except Exception:
                logger.exception("Falha ao enviar notificação para consulta %s", consulta_id)
                resultado["falhas"] += 1
    return resultado
