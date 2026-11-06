import asyncio

import flet as ft

try:
    from flet_firebase_messaging import (
        FirebaseMessaging,
        FirebaseMessagingErrorEvent,
        FirebaseMessagingNotificationEvent,
        FirebaseMessagingRegisteredEvent,
    )
except ModuleNotFoundError:  # pragma: no cover - depende do pacote opcional de notificações.
    class FirebaseMessagingRegisteredEvent:  # type: ignore[no-redef]
        pass

    class FirebaseMessagingNotificationEvent:  # type: ignore[no-redef]
        pass

    class FirebaseMessagingErrorEvent:  # type: ignore[no-redef]
        pass

    class FirebaseMessaging:  # type: ignore[no-redef]
        def __init__(self, *args, **kwargs):
            self.args = args
            self.kwargs = kwargs

        async def register(self, *_args, **_kwargs):
            raise RuntimeError(
                "O pacote flet_firebase_messaging não está instalado neste ambiente."
            )

from auth_client import FirebaseAuthClient, FirebaseAuthError
from Pages.agenda import build_agenda_page
from Pages.dashboard import build_dashboard_page
from Pages.pacientes import build_pacientes_page


def main(page: ft.Page):
    page.title = "Meu Consultório"
    page.theme_mode = ft.ThemeMode.LIGHT
    page.padding = 0
    page.spacing = 0
    if page.platform in (
        ft.PagePlatform.LINUX,
        ft.PagePlatform.MACOS,
        ft.PagePlatform.WINDOWS,
    ):
        page.window.resizable = True
        page.window.maximized = True

    notificacoes_android = page.platform == ft.PagePlatform.ANDROID
    status_notificacoes = ft.Text(
        (
            "Notificações ainda não ativadas."
            if notificacoes_android
            else "Notificações disponíveis apenas no app Android."
        ),
        size=13,
        color=ft.Colors.GREY_700,
    )
    api_url_field = ft.TextField(
        label="Endereço HTTPS da API",
        hint_text="https://sua-api.exemplo.com",
        expand=True,
        dense=True,
        border=ft.OutlineInputBorder(border_radius=10),
        read_only=True,
    )
    cliente_autenticacao = FirebaseAuthClient()
    try:
        url_api_configurada = cliente_autenticacao.api_base_url()
    except FirebaseAuthError as erro:
        url_api_configurada = ""
        status_configuracao_api = str(erro)
    else:
        status_configuracao_api = f"API configurada: {url_api_configurada}"
    api_url_display = ft.Text(
        status_configuracao_api,
        size=13,
        color=ft.Colors.GREY_700 if url_api_configurada else ft.Colors.RED_700,
        selectable=True,
    )
    email_login = ft.TextField(
        label="E-mail",
        keyboard_type=ft.KeyboardType.EMAIL,
        border=ft.OutlineInputBorder(border_radius=10),
    )
    senha_login = ft.TextField(
        label="Senha",
        password=True,
        can_reveal_password=True,
        border=ft.OutlineInputBorder(border_radius=10),
    )
    status_login = ft.Text(size=13, color=ft.Colors.RED_700)
    botao_entrar = ft.Button(
        "Entrar",
        icon=ft.Icons.LOGIN,
        disabled=not url_api_configurada,
    )
    pagina_conteudo = ft.Container(expand=True)
    pagina_atual = "dashboard"
    sessao_iniciada = False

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

    servico_notificacoes = (
        FirebaseMessaging(
            on_registered=ao_registrar_dispositivo,
            on_error=ao_falhar_registro,
            on_notification=ao_receber_notificacao,
        )
        if notificacoes_android
        else None
    )

    async def ativar_notificacoes(e=None):
        if servico_notificacoes is None:
            status_notificacoes.value = "Notificações disponíveis apenas no app Android."
            status_notificacoes.color = ft.Colors.GREY_700
            page.update()
            return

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
        nonlocal pagina_atual
        pagina_atual = destino
        if destino == "agenda":
            pagina_conteudo.content = build_agenda_page(page)
        elif destino == "pacientes":
            pagina_conteudo.content = build_pacientes_page(page)
        else:
            pagina_conteudo.content = build_dashboard_page(page)
        indice = {"dashboard": 0, "agenda": 1, "pacientes": 2}[destino]
        navigation_bar.selected_index = indice
        navigation_bar.update()
        page.update()

    async def entrar(e=None):
        nonlocal sessao_iniciada
        url = url_api_configurada
        email = email_login.value or ""
        senha = senha_login.value or ""
        if not url:
            status_login.value = status_configuracao_api
            status_login.color = ft.Colors.RED_700
            page.update()
            return
        botao_entrar.disabled = True
        status_login.value = "Validando sua conta..."
        status_login.color = ft.Colors.BLUE_700
        page.update()
        try:
            await asyncio.to_thread(cliente_autenticacao.sign_in, email, senha)
            await asyncio.to_thread(
                cliente_autenticacao.verify_administrator,
                url,
            )
        except FirebaseAuthError as erro:
            cliente_autenticacao.sign_out()
            senha_login.value = ""
            status_login.value = str(erro)
            status_login.color = ft.Colors.RED_700
        else:
            senha_login.value = ""
            api_url_field.value = url.strip().rstrip("/")
            api_url_field.read_only = True
            sessao_iniciada = True
            page.controls.clear()
            page.add(aplicativo)
            ajustar_navegacao()
            navegar_pagina("dashboard")
        finally:
            botao_entrar.disabled = False
            page.update()

    async def recuperar_senha(e=None):
        email = email_login.value or ""
        status_login.value = "Solicitando recuperação de senha..."
        status_login.color = ft.Colors.BLUE_700
        page.update()
        try:
            await asyncio.to_thread(
                cliente_autenticacao.send_password_reset,
                email,
            )
        except FirebaseAuthError as erro:
            status_login.value = str(erro)
            status_login.color = ft.Colors.RED_700
        else:
            status_login.value = (
                "Se este e-mail estiver cadastrado, você receberá as instruções "
                "de recuperação."
            )
            status_login.color = ft.Colors.GREEN_700
        page.update()

    botao_entrar.on_click = entrar

    async def encerrar_sessao(e=None):
        nonlocal sessao_iniciada
        mensagem = "Sessão encerrada."
        try:
            await asyncio.to_thread(
                cliente_autenticacao.sign_out,
                api_url_field.value,
            )
        except FirebaseAuthError as erro:
            mensagem = str(erro)
        finally:
            sessao_iniciada = False
            api_url_field.value = ""
            api_url_field.read_only = False
            status_login.value = mensagem
            status_login.color = (
                ft.Colors.GREEN_700
                if mensagem == "Sessão encerrada."
                else ft.Colors.RED_700
            )
            page.controls.clear()
            page.add(tela_login)
            page.update()

    sidebar = ft.Container(
        width=248,
        bgcolor=ft.Colors.GREEN_600,
        padding=20,
        content=ft.Column(
            controls=[
                ft.Container(
                    content=ft.Image(
                        src="Sistemas_Python/Agendamentos/img/logoOficial.png",
                        width=330,
                        height=250,
                    ),
                    alignment=ft.Alignment.CENTER,
                ),
                ft.Text(
                    "Agendamentos",
                    size=25,
                    weight=ft.FontWeight.BOLD,
                    color=ft.Colors.WHITE,
                    text_align=ft.TextAlign.CENTER,
                ),
                ft.Text(
                    "Painel administrativo",
                    size=16,
                    color=ft.Colors.GREEN_100,
                    text_align=ft.TextAlign.CENTER,
                ),
                ft.Divider(color=ft.Colors.GREEN_800),
                ft.TextButton(
                    content=ft.Text("Dashboard", size=18),
                    icon=ft.Icons.DASHBOARD,
                    on_click=lambda e: navegar_pagina("dashboard"),
                    style=ft.ButtonStyle(
                        color=ft.Colors.WHITE,
                        alignment=ft.Alignment.CENTER_LEFT,
                    ),
                ),
                ft.TextButton(
                    content=ft.Text("Agendamentos", size=18),
                    icon=ft.Icons.CALENDAR_MONTH,
                    on_click=lambda e: navegar_pagina("agenda"),
                    style=ft.ButtonStyle(
                        color=ft.Colors.WHITE,
                        alignment=ft.Alignment.CENTER_LEFT,
                    ),
                ),
                ft.TextButton(
                    content=ft.Text("Pacientes", size=18),
                    icon=ft.Icons.PERSON,
                    on_click=lambda e: navegar_pagina("pacientes"),
                    style=ft.ButtonStyle(
                        color=ft.Colors.WHITE,
                        alignment=ft.Alignment.CENTER_LEFT,
                    ),
                ),
            ],
            spacing=12,
            alignment=ft.MainAxisAlignment.START,
            horizontal_alignment=ft.CrossAxisAlignment.STRETCH,
        ),
    )

    navigation_rail = ft.Container(
        width=78,
        bgcolor=ft.Colors.GREEN_600,
        padding=8,
        content=ft.Column(
            controls=[
                ft.IconButton(
                    ft.Icons.DASHBOARD,
                    tooltip="Dashboard",
                    icon_color=ft.Colors.WHITE,
                    on_click=lambda e: navegar_pagina("dashboard"),
                ),
                ft.IconButton(
                    ft.Icons.CALENDAR_MONTH,
                    tooltip="Agendamentos",
                    icon_color=ft.Colors.WHITE,
                    on_click=lambda e: navegar_pagina("agenda"),
                ),
                ft.IconButton(
                    ft.Icons.PERSON,
                    tooltip="Pacientes",
                    icon_color=ft.Colors.WHITE,
                    on_click=lambda e: navegar_pagina("pacientes"),
                ),
            ],
            spacing=12,
            horizontal_alignment=ft.CrossAxisAlignment.CENTER,
        ),
    )

    navigation_bar = ft.NavigationBar(
        destinations=[
            ft.NavigationBarDestination(
                icon=ft.Icons.DASHBOARD,
                label="Dashboard",
            ),
            ft.NavigationBarDestination(
                icon=ft.Icons.CALENDAR_MONTH,
                label="Agenda",
            ),
            ft.NavigationBarDestination(
                icon=ft.Icons.PERSON,
                label="Pacientes",
            ),
        ],
        selected_index=0,
        on_change=lambda e: navegar_pagina(
            ("dashboard", "agenda", "pacientes")[e.control.selected_index]
        ),
    )

    conteudo_principal = ft.Container(
        expand=True,
        padding=ft.Padding.symmetric(horizontal=16, vertical=12),
        bgcolor=ft.Colors.WHITE,
        content=ft.Column(
            expand=True,
            controls=[
                ft.ResponsiveRow(
                    controls=[
                        ft.Container(
                            content=api_url_field,
                            col={"xs": 12, "md": 8},
                        ),
                        ft.Container(
                            content=ft.Button(
                                "Ativar notificações",
                                icon=ft.Icons.NOTIFICATIONS_ACTIVE,
                                on_click=ativar_notificacoes,
                                disabled=not notificacoes_android,
                            ),
                            col={"xs": 8, "md": 3},
                        ),
                        ft.Container(
                            content=ft.TextButton(
                                "Sair",
                                icon=ft.Icons.LOGOUT,
                                on_click=encerrar_sessao,
                            ),
                            col={"xs": 4, "md": 1},
                        ),
                    ],
                    spacing=10,
                    run_spacing=6,
                ),
                status_notificacoes,
                ft.Divider(height=1, color=ft.Colors.GREY_200),
                pagina_conteudo,
            ],
            spacing=10,
        ),
    )

    area_principal = ft.Row(
        controls=[sidebar, navigation_rail, conteudo_principal],
        spacing=0,
        expand=True,
        vertical_alignment=ft.CrossAxisAlignment.STRETCH,
    )

    aplicativo = ft.Column(
        expand=True,
        spacing=0,
        controls=[area_principal, navigation_bar],
    )

    tela_login = ft.Container(
        expand=True,
        alignment=ft.Alignment.CENTER,
        padding=24,
        content=ft.Container(
            width=460,
            padding=28,
            border_radius=16,
            bgcolor=ft.Colors.WHITE,
            shadow=ft.BoxShadow(
                blur_radius=18,
                color=ft.Colors.with_opacity(0.12, ft.Colors.BLACK),
                offset=ft.Offset(0, 6),
            ),
            content=ft.Column(
                tight=True,
                spacing=16,
                controls=[
                    ft.Icon(
                        ft.Icons.MEDICAL_SERVICES,
                        size=42,
                        color=ft.Colors.GREEN_600,
                    ),
                    ft.Text(
                        "Meu Consultório",
                        size=26,
                        weight=ft.FontWeight.BOLD,
                        text_align=ft.TextAlign.CENTER,
                    ),
                    ft.Text(
                        "Entre com a conta administrativa para acessar o sistema.",
                        size=14,
                        color=ft.Colors.GREY_700,
                        text_align=ft.TextAlign.CENTER,
                    ),
                    api_url_display,
                    email_login,
                    senha_login,
                    botao_entrar,
                    ft.TextButton(
                        "Esqueci minha senha",
                        on_click=recuperar_senha,
                    ),
                    status_login,
                ],
                horizontal_alignment=ft.CrossAxisAlignment.STRETCH,
            ),
        ),
    )

    def ajustar_navegacao(e=None):
        if not sessao_iniciada:
            return
        largura = page.width or 1200
        sidebar.visible = largura >= 900
        navigation_rail.visible = 600 <= largura < 900
        navigation_bar.visible = largura < 600
        conteudo_principal.padding = (
            ft.Padding.symmetric(horizontal=10, vertical=8)
            if largura < 600
            else ft.Padding.symmetric(horizontal=20, vertical=16)
        )
        page.update()

    page.on_resize = ajustar_navegacao
    page.add(tela_login)


ft.run(main)
