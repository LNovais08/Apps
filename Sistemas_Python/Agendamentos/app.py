import flet as ft
from flet_firebase_messaging import (
    FirebaseMessaging,
    FirebaseMessagingErrorEvent,
    FirebaseMessagingNotificationEvent,
    FirebaseMessagingRegisteredEvent,
)
from Pages.agenda import build_agenda_page
from Pages.dashboard import build_dashboard_page
from Pages.pacientes import build_pacientes_page


def main(page: ft.Page):
    page.title = "Agendamentos"
    page.theme_mode = ft.ThemeMode.LIGHT
    page.padding = 0
    page.spacing = 0
    page.window.resizable = False
    page.window.maximized = True

    status_notificacoes = ft.Text(
        "Notificações ainda não ativadas.",
        size=13,
        color=ft.Colors.GREY_700,
    )
    api_url_field = ft.TextField(
        label="Endereço HTTPS da API",
        hint_text="https://sua-api.exemplo.com",
        expand=True,
        dense=True,
        border_radius=10,
    )

    def ao_registrar_dispositivo(evento: FirebaseMessagingRegisteredEvent):
        status_notificacoes.value = "Este celular foi registrado para receber notificações."
        status_notificacoes.color = ft.Colors.GREEN_700
        page.update()

    def ao_falhar_registro(evento: FirebaseMessagingErrorEvent):
        status_notificacoes.value = f"Não foi possível ativar notificações: {evento.message}"
        status_notificacoes.color = ft.Colors.RED_700
        page.update()

    def ao_receber_notificacao(evento: FirebaseMessagingNotificationEvent):
        status_notificacoes.value = f"{evento.title}: {evento.body}"
        status_notificacoes.color = ft.Colors.BLUE_700
        page.update()

    servico_notificacoes = FirebaseMessaging(
        on_registered=ao_registrar_dispositivo,
        on_error=ao_falhar_registro,
        on_notification=ao_receber_notificacao,
    )

    async def ativar_notificacoes(e=None):
        status_notificacoes.value = "Solicitando permissão e registrando este celular..."
        status_notificacoes.color = ft.Colors.BLUE_700
        page.update()
        try:
            await servico_notificacoes.register(api_url_field.value or "")
        except Exception as erro:
            status_notificacoes.value = f"Não foi possível ativar notificações: {erro}"
            status_notificacoes.color = ft.Colors.RED_700
            page.update()

    def navegar_pagina(destino: str):
        if destino == "agenda":
            pagina_conteudo.content = build_agenda_page(page)
        elif destino == "pacientes":
            pagina_conteudo.content = build_pacientes_page(page)
        else:
            pagina_conteudo.content = build_dashboard_page(page)
        page.update()

    sidebar = ft.Container(
        width=page.width * 0.30,
        bgcolor=ft.Colors.GREEN_600,
        padding=25,
        alignment=ft.Alignment.CENTER_LEFT,
        content=ft.Column(
            controls=[
                ft.Container(
                    content=ft.Image(
                        src="img/logoOficial.png",
                        width=220,
                        height=220,
                    ),
                    alignment=ft.Alignment.CENTER,
                ),

                ft.Text(
                    "Clínica Odontológica",
                    size=32,
                    weight=ft.FontWeight.BOLD,
                    color=ft.Colors.WHITE,
                ),

                ft.Text(
                    "Painel administrativo",
                    size=20,
                    color=ft.Colors.GREEN_100,
                ),

                ft.Divider(color=ft.Colors.GREEN_800),

                ft.Container(height=12),

                ft.TextButton(
                    content=ft.Text("Dashboard", size=18),
                    icon=ft.Icons.DASHBOARD,
                    on_click=lambda e: navegar_pagina("dashboard"),
                    style=ft.ButtonStyle(
                        color=ft.Colors.WHITE
                    ),
                ),

                ft.TextButton(
                    content=ft.Text("Agendamentos", size=18),
                    icon=ft.Icons.CALENDAR_MONTH,
                    on_click=lambda e: navegar_pagina("agenda"),
                    style=ft.ButtonStyle(
                        color=ft.Colors.WHITE
                    ),
                ),

                ft.TextButton(
                    content=ft.Text("Pacientes", size=18),
                    icon=ft.Icons.PERSON,
                    on_click=lambda e: navegar_pagina("pacientes"),
                    style=ft.ButtonStyle(
                        color=ft.Colors.WHITE
                    ),
                ),
            ],

            spacing=20,
            alignment=ft.MainAxisAlignment.START,
            horizontal_alignment=ft.CrossAxisAlignment.START,
        ),
    )

    pagina_conteudo = ft.Container(expand=True)

    conteudo_principal = ft.Container(
        expand=True,
        padding=20,
        bgcolor=ft.Colors.WHITE,
        content=ft.Column(
            expand=True,
            controls=[
                ft.Row(
                    controls=[
                        api_url_field,
                        ft.ElevatedButton(
                            "Ativar notificações",
                            icon=ft.Icons.NOTIFICATIONS_ACTIVE,
                            on_click=ativar_notificacoes,
                        ),
                    ],
                    vertical_alignment=ft.CrossAxisAlignment.CENTER,
                ),
                status_notificacoes,
                ft.Divider(height=1, color=ft.Colors.GREY_200),
                pagina_conteudo,
            ],
            spacing=10,
        ),
    )

    page.add(
        ft.Row(
            controls=[sidebar, conteudo_principal],
            spacing=0,
            expand=True,
            vertical_alignment=ft.CrossAxisAlignment.START,
        )
    )

    navegar_pagina("dashboard")


ft.run(main)
