import json
import os
import sqlite3
import subprocess
import sys
from contextlib import closing
from pathlib import Path

import flet as ft
from users import ensure_user_status

BASE_DIR = Path(__file__).resolve().parent
DB_PATH = BASE_DIR / "db" / "cadastrosU.db"
LOGIN_IMAGE = BASE_DIR / "img" / "login-painel.png"
PREFERENCES_PATH = Path(os.environ.get("LOCALAPPDATA", Path.home())) / "SuperMarketPDV" / "login.json"


async def main(page: ft.Page):
    page.theme_mode = ft.ThemeMode.LIGHT
    page.title = "SuperMarket"
    page.padding = 0
    page.bgcolor = "#F5F8F6"
    page.window.resizable = True
    page.window.min_width = 700
    page.window.min_height = 600
    await page.window.center()
    page.window.maximized = True

    email_login = ft.TextField(
        hint_text="seu.email@supermarket.com",
        text_size=13,
        color="#263F36",
        border_color="#C9D0CC",
        focused_border_color="#206149",
        border_radius=8,
        dense=True,
        prefix_icon=ft.Icons.PERSON_OUTLINE,
    )
    senha_login = ft.TextField(
        hint_text="••••••••",
        text_size=13,
        color="#263F36",
        border_color="#C9D0CC",
        focused_border_color="#206149",
        border_radius=8,
        dense=True,
        password=True,
        can_reveal_password=True,
        prefix_icon=ft.Icons.KEY_OUTLINED,
    )
    lembrar = ft.Checkbox(
        label="Lembrar de mim",
        value=False,
        active_color="#205F49",
        label_style=ft.TextStyle(size=12, color="#26312C"),
    )
    try:
        with PREFERENCES_PATH.open(encoding="utf-8") as file:
            preferences = json.load(file)
        if not isinstance(preferences, dict) or not isinstance(preferences.get("email"), str):
            raise ValueError("Formato de preferência inválido")
        email_login.value = preferences["email"]
        lembrar.value = True
    except FileNotFoundError:
        pass
    except (OSError, ValueError) as exc:
        email_login.error = f"Não foi possível carregar o e-mail salvo: {exc}"

    def show_help(_event):
        page.show_dialog(
            ft.AlertDialog(
                title=ft.Text("Precisa de ajuda?"),
                content=ft.Text("Para solicitar acesso ou recuperar sua senha, fale com o gerente ou administrador."),
                actions=[ft.TextButton("Entendi", on_click=lambda _: page.pop_dialog())],
            )
        )

    async def logar_clicked(_event):
        email1 = email_login.value
        senha1 = senha_login.value
        email_login.error = None
        senha_login.error = None
        if not email1:
            email_login.error = "Preencha seu E-mail"
            page.update()
            return
        if not senha1:
            senha_login.error = "Preencha sua Senha"
            page.update()
            return

        try:
            ensure_user_status(DB_PATH)
            with closing(sqlite3.connect(DB_PATH)) as conn:
                result = conn.execute(
                    "SELECT id, nome, Tel, email, sexo, grau FROM cadastros_Usuarios "
                    "WHERE email=? AND senha=? AND ativo=1",
                    (email1, senha1),
                ).fetchone()
        except sqlite3.Error as exc:
            email_login.error = f"Não foi possível acessar os usuários: {exc}"
            page.update()
            return
        if not result:
            email_login.error = "E-mail ou senha incorretos"
            senha_login.value = ""
            page.update()
            return

        try:
            if lembrar.value:
                PREFERENCES_PATH.parent.mkdir(parents=True, exist_ok=True)
                with PREFERENCES_PATH.open("w", encoding="utf-8") as file:
                    json.dump({"email": email1}, file)
            else:
                PREFERENCES_PATH.unlink(missing_ok=True)
        except OSError as exc:
            email_login.error = f"Não foi possível atualizar o e-mail salvo: {exc}"
            page.update()
            return

        user_info = {
            "id": result[0],
            "nome": result[1],
            "email": result[3],
            "sexo": result[4],
            "grau": result[5],
        }
        with (BASE_DIR / "temp_user_info.json").open("w", encoding="utf-8") as file:
            json.dump(user_info, file)
        subprocess.Popen([sys.executable, "-m", "principal.pdv"], cwd=BASE_DIR)
        await page.window.close()

    entrar = ft.FilledButton(
        content=ft.Row(
            [ft.Container(expand=True), ft.Text("Entrar", size=13, weight=ft.FontWeight.W_600),
             ft.Container(content=ft.Icon(ft.Icons.CHEVRON_RIGHT, size=20), expand=True, alignment=ft.Alignment.CENTER_RIGHT)],
            spacing=0,
        ),
        height=40,
        color="white",
        bgcolor="#205E49",
        style=ft.ButtonStyle(shape=ft.RoundedRectangleBorder(radius=8)),
        on_click=logar_clicked,
    )
    card = ft.Container(
        width=390,
        padding=30,
        bgcolor="white",
        border_radius=12,
        border=ft.Border.all(1, "#E0E7E1"),
        shadow=ft.BoxShadow(blur_radius=16, color="#190F3023", offset=ft.Offset(0, 6)),
        content=ft.Column(
            [
                ft.Row([
                    ft.Container(
                        content=ft.Text("SISTEMA PDV", size=10, color="#215F49", weight=ft.FontWeight.W_600),
                        bgcolor="#E3F3E9",
                        border_radius=20,
                        padding=ft.Padding.symmetric(horizontal=9, vertical=4),
                    ),
                ]),
                ft.Text("Bem-vindo de volta", size=25, color="#194A39", weight=ft.FontWeight.BOLD),
                ft.Text("Entre para acessar o sistema de vendas.", size=13, color="#59656B"),
                ft.Container(height=5),
                ft.Column(
                    [ft.Text("E-mail", size=13, color="#1F2925", weight=ft.FontWeight.W_600), email_login],
                    spacing=5,
                    horizontal_alignment=ft.CrossAxisAlignment.STRETCH,
                ),
                ft.Column(
                    [ft.Text("Senha", size=13, color="#1F2925", weight=ft.FontWeight.W_600), senha_login],
                    spacing=5,
                    horizontal_alignment=ft.CrossAxisAlignment.STRETCH,
                ),
                ft.Row(
                    [
                        lembrar,
                        ft.TextButton(
                            "Esqueci a senha",
                            on_click=show_help,
                            style=ft.ButtonStyle(color="#205E49", padding=0),
                        ),
                    ],
                    alignment=ft.MainAxisAlignment.SPACE_BETWEEN,
                    vertical_alignment=ft.CrossAxisAlignment.CENTER,
                ),
                entrar,
                ft.Text(
                    "Precisa de acesso? Fale com o gerente ou administrador.",
                    size=11,
                    color="#626D70",
                    text_align=ft.TextAlign.CENTER,
                ),
            ],
            spacing=9,
            tight=True,
            horizontal_alignment=ft.CrossAxisAlignment.STRETCH,
        ),
    )
    compact_brand = ft.Text(
        "SuperMarket", size=16, color="#194A39", weight=ft.FontWeight.BOLD,
        expand=True, visible=False,
    )
    header = ft.Row(
        [
            compact_brand,
            ft.Icon(ft.Icons.LANGUAGE, size=16, color="#48595A"),
            ft.Text("PT-BR", size=12, color="#364544"),
            ft.Icon(ft.Icons.KEYBOARD_ARROW_DOWN, size=16, color="#48595A"),
            ft.TextButton(
                "Ajuda",
                icon=ft.Icons.HELP_OUTLINE,
                on_click=show_help,
                style=ft.ButtonStyle(color="#364544"),
            ),
        ],
        spacing=4,
        alignment=ft.MainAxisAlignment.END,
        vertical_alignment=ft.CrossAxisAlignment.CENTER,
    )
    right_panel = ft.Container(
        expand=True,
        padding=ft.Padding.symmetric(horizontal=24),
        content=ft.Column(
            [
                ft.Container(content=header, height=55),
                ft.Container(content=card, alignment=ft.Alignment.CENTER, expand=True),
                ft.Container(height=20),
            ],
            spacing=0,
            expand=True,
        ),
    )
    left_panel = ft.Container(
        expand=True,
        image=ft.DecorationImage(src=str(LOGIN_IMAGE), fit=ft.BoxFit.COVER),
        content=ft.Semantics(
            label="SuperMarket. Gestão inteligente para o seu mercado.",
            image=True,
            content=ft.Container(expand=True),
        ),
    )

    def adjust_layout(_event):
        if page.width is not None:
            left_panel.visible = page.width >= 860
            compact_brand.visible = not left_panel.visible
            page.update()

    page.on_resize = adjust_layout
    adjust_layout(None)
    page.add(ft.Row([left_panel, right_panel], expand=True, spacing=0))


if __name__ == "__main__":
    ft.run(main)
