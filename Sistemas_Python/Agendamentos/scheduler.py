import logging
import os
from datetime import time
from zoneinfo import ZoneInfo

from apscheduler.schedulers.background import BackgroundScheduler
from apscheduler.triggers.cron import CronTrigger
from apscheduler.triggers.interval import IntervalTrigger

from notification_service import enviar_notificacoes_do_dia

logger = logging.getLogger(__name__)
_scheduler = None


def iniciar_agendador():
    """Agenda o envio diário; deve ser iniciado por apenas um processo da API."""
    global _scheduler
    if _scheduler and _scheduler.running:
        return _scheduler

    timezone = ZoneInfo(os.getenv("TIMEZONE", "America/Sao_Paulo"))
    horario = time.fromisoformat(os.getenv("DAILY_NOTIFICATION_TIME", "07:00"))
    _scheduler = BackgroundScheduler(timezone=timezone)
    intervalo_minutos = max(1, int(os.getenv("NOTIFICATION_POLL_MINUTES", "5")))
    _scheduler.add_job(
        enviar_notificacoes_do_dia,
        trigger=IntervalTrigger(minutes=intervalo_minutos, timezone=timezone),
        id="novas-consultas-do-dia",
        replace_existing=True,
        max_instances=1,
        coalesce=True,
    )
    _scheduler.add_job(
        enviar_notificacoes_do_dia,
        trigger=CronTrigger(hour=horario.hour, minute=horario.minute, timezone=timezone),
        id="notificacoes-consultas-do-dia",
        replace_existing=True,
        max_instances=1,
        coalesce=True,
    )
    _scheduler.start()
    logger.info(
        "Verificação de notificações a cada %s minutos e reforço às %s (%s)",
        intervalo_minutos,
        horario.isoformat(),
        timezone,
    )
    return _scheduler


def parar_agendador():
    global _scheduler
    if _scheduler and _scheduler.running:
        _scheduler.shutdown(wait=False)
    _scheduler = None
