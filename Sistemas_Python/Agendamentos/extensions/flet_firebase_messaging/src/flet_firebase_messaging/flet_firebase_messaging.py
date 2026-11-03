from dataclasses import dataclass
from typing import Optional
from urllib.parse import urlsplit

from flet.controls.base_control import control
from flet.controls.control_event import Event, EventHandler
from flet.controls.services.service import Service

__all__ = [
    "FirebaseMessaging",
    "FirebaseMessagingErrorEvent",
    "FirebaseMessagingNotificationEvent",
    "FirebaseMessagingRegisteredEvent",
]


@dataclass
class FirebaseMessagingRegisteredEvent(Event["FirebaseMessaging"]):
    fid: str


@dataclass
class FirebaseMessagingErrorEvent(Event["FirebaseMessaging"]):
    message: str


@dataclass
class FirebaseMessagingNotificationEvent(Event["FirebaseMessaging"]):
    title: Optional[str]
    body: Optional[str]


@control("FirebaseMessaging")
class FirebaseMessaging(Service):
    on_registered: Optional[EventHandler[FirebaseMessagingRegisteredEvent]] = None
    on_error: Optional[EventHandler[FirebaseMessagingErrorEvent]] = None
    on_notification: Optional[EventHandler[FirebaseMessagingNotificationEvent]] = None

    async def register(self, api_url: str) -> None:
        parsed_url = urlsplit(api_url.strip())
        if (
            parsed_url.scheme.lower() != "https"
            or not parsed_url.hostname
            or parsed_url.username
            or parsed_url.password
            or parsed_url.query
            or parsed_url.fragment
        ):
            raise ValueError("Informe o endereço HTTPS público da API.")

        await self._invoke_method(
            "register",
            {"api_url": api_url.strip().rstrip("/")},
        )
