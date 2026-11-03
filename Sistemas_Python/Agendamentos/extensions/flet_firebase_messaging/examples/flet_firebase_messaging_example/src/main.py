import flet as ft

from flet_firebase_messaging import (
    FirebaseMessaging,
    FirebaseMessagingErrorEvent,
    FirebaseMessagingNotificationEvent,
    FirebaseMessagingRegisteredEvent,
)


def main(page: ft.Page):
    status = ft.Text("Notificações ainda não ativadas.")
    api_url = ft.TextField(
        label="Endereço HTTPS da API",
        hint_text="https://sua-api.exemplo.com",
        expand=True,
    )

    def on_registered(_event: FirebaseMessagingRegisteredEvent):
        status.value = "Dispositivo registrado."
        page.update()

    def on_error(event: FirebaseMessagingErrorEvent):
        status.value = f"Falha: {event.message}"
        page.update()

    def on_notification(event: FirebaseMessagingNotificationEvent):
        status.value = f"{event.title}: {event.body}"
        page.update()

    messaging = FirebaseMessaging(
        on_registered=on_registered,
        on_error=on_error,
        on_notification=on_notification,
    )

    async def register(_event):
        try:
            await messaging.register(api_url.value or "")
        except Exception as error:
            status.value = f"Falha: {error}"
            page.update()

    page.add(
        ft.Row(
            [
                api_url,
                ft.Button("Ativar notificações", on_click=register),
            ]
        ),
        status,
    )


ft.run(main)
