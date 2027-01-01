import sqlite3
from pathlib import Path

import flet as ft
from users import User, list_users, save_user, set_active


def build_users_page(page: ft.Page, db_path: Path, actor_id: int, actor_name: str) -> ft.Container:
    green = "#24684F"
    text = "#142032"
    muted = "#65716C"
    selected_id: int | None = None
    page_number = 0
    page_size = 7

    def field(label, icon, **kwargs):
        return ft.TextField(label=label, prefix_icon=icon, dense=True, text_size=13, **kwargs)

    name = field("Nome", ft.Icons.PERSON_OUTLINE, hint_text="Nome completo")
    phone = field("Telefone", ft.Icons.PHONE_OUTLINED, hint_text="(11) 99999-9999")
    email = field("E-mail", ft.Icons.EMAIL_OUTLINED, hint_text="exemplo@supermarket.com")
    password = field("Senha", ft.Icons.KEY_OUTLINED, password=True, can_reveal_password=True)
    gender = ft.RadioGroup(content=ft.Row([
        ft.Radio(value="Feminino", label="Feminino", active_color=green, width=120),
        ft.Radio(value="Masculino", label="Masculino", active_color=green, width=120),
    ], wrap=True, spacing=4))
    role = ft.Dropdown(label="Perfil de acesso", dense=True, expand=True, options=[
        ft.DropdownOption(key="Admin", text="Administrador"),
        ft.DropdownOption(key="Funcionário", text="Funcionário"),
    ])
    heading = ft.Text("Novo Usuário", size=17, weight=ft.FontWeight.W_600, color=text)
    message = ft.Text("", size=12, color="#B3443D", visible=False)
    search = field("Buscar usuários", ft.Icons.SEARCH, hint_text="Nome, e-mail ou perfil", width=290)
    filter_role = ft.Dropdown(value="", width=165, dense=True, text_size=12, options=[
        ft.DropdownOption(key="", text="Todos os perfis"),
        ft.DropdownOption(key="Admin", text="Administrador"),
        ft.DropdownOption(key="Funcionário", text="Funcionário"),
    ])
    table = ft.DataTable(
        columns=[ft.DataColumn(label=ft.Text(v, size=12, color=text)) for v in
                 ("Nome", "E-mail", "Perfil", "Status", "Ações")],
        rows=[], heading_row_color="#F3F6F4", heading_row_height=40,
        data_row_min_height=48, data_row_max_height=48, column_spacing=22,
    )
    count = ft.Text("", size=12, color=muted)
    position = ft.Text("", size=11, color=muted)
    previous = ft.TextButton("Anterior")
    next_button = ft.TextButton("Próximo")
    cancel_edit = ft.TextButton("Cancelar edição", visible=False)
    submit = ft.FilledButton("Cadastrar", icon=ft.Icons.PERSON_ADD_OUTLINED, bgcolor=green, color="white")

    def show_message(value: str, error: bool = True):
        message.value = value
        message.visible = bool(value)
        message.color = "#B3443D" if error else green

    def clear_form(_event=None):
        nonlocal selected_id
        selected_id = None
        name.value = phone.value = email.value = password.value = ""
        gender.value = role.value = None
        heading.value = "Novo Usuário"
        password.label = "Senha"
        submit.content = "Cadastrar"
        cancel_edit.visible = False
        show_message("")
        page.update()

    def edit(user: User):
        def handler(_event):
            nonlocal selected_id
            selected_id = user.id
            name.value, phone.value, email.value = user.name, user.phone, user.email
            gender.value = user.gender if user.gender in ("Feminino", "Masculino") else None
            role.value = user.role if user.role in ("Admin", "Funcionário") else None
            password.value = ""
            password.label = "Nova senha (opcional)"
            heading.value = "Editar Usuário"
            submit.content = "Salvar alterações"
            cancel_edit.visible = True
            show_message("")
            page.update()
        return handler

    def toggle(user: User):
        def handler(_event):
            action = "Desativar" if user.active else "Reativar"

            def confirm(_event):
                try:
                    set_active(db_path, actor_id, user.id, not user.active)
                except (sqlite3.Error, ValueError) as exc:
                    page.pop_dialog()
                    show_message(f"Não foi possível alterar o status: {exc}")
                    page.update()
                    return
                page.pop_dialog()
                if refresh():
                    show_message("Status atualizado.", False)
                page.update()

            page.show_dialog(ft.AlertDialog(
                title=ft.Text(f"{action} usuário"),
                content=ft.Text(f"{action} {user.name}? " +
                                ("O acesso ao sistema será bloqueado." if user.active else "O acesso será permitido.")),
                actions=[ft.TextButton("Cancelar", on_click=lambda event: page.pop_dialog()),
                         ft.TextButton(action, on_click=confirm)],
            ))
        return handler

    def refresh(_event=None, reset=False):
        nonlocal page_number
        if reset:
            page_number = 0
        try:
            users = list_users(db_path, (search.value or "").strip(), filter_role.value or "")
            page_number = min(page_number, max(0, (len(users) - 1) // page_size))
            shown = users[page_number * page_size:(page_number + 1) * page_size]
            table.rows = [
                ft.DataRow(cells=[
                    ft.DataCell(ft.Text(user.name, size=11)),
                    ft.DataCell(ft.Text(user.email, size=11)),
                    ft.DataCell(ft.Text("Administrador" if user.role == "Admin" else user.role, size=11)),
                    ft.DataCell(ft.Container(content=ft.Text("Ativo" if user.active else "Inativo",
                                                             size=11, color=green if user.active else muted),
                                             bgcolor="#E1F4E9" if user.active else "#EFF2F3",
                                             padding=5, border_radius=5)),
                    ft.DataCell(ft.Row([
                        ft.IconButton(icon=ft.Icons.EDIT_OUTLINED, icon_size=18,
                                      tooltip="Editar", on_click=edit(user)),
                        ft.IconButton(icon=ft.Icons.PERSON_OFF_OUTLINED if user.active else ft.Icons.PERSON_ADD_OUTLINED,
                                      icon_size=18, tooltip="Desativar" if user.active else "Reativar",
                                      on_click=toggle(user)),
                    ], spacing=0)),
                ]) for user in shown
            ]
            count.value = f"{sum(user.active for user in users)} usuários ativos"
            start = page_number * page_size + 1 if users else 0
            position.value = f"Exibindo {start}-{page_number * page_size + len(shown)} de {len(users)} usuários"
            previous.disabled = page_number == 0
            next_button.disabled = (page_number + 1) * page_size >= len(users)
        except sqlite3.Error as exc:
            table.rows = []
            count.value = position.value = ""
            show_message(f"Não foi possível carregar os usuários: {exc}")
            page.update()
            return False
        page.update()
        return True

    def change_page(delta):
        def handler(_event):
            nonlocal page_number
            page_number = max(0, page_number + delta)
            refresh()
        return handler

    def submit_user(_event):
        try:
            save_user(db_path, actor_id, selected_id, name.value or "", phone.value or "",
                      email.value or "", gender.value or "", role.value or "", password.value or "")
        except (sqlite3.Error, ValueError) as exc:
            show_message(str(exc))
            page.update()
            return
        clear_form()
        if refresh(reset=True):
            show_message("Usuário salvo com sucesso.", False)
        page.update()

    def format_phone(event):
        digits = "".join(c for c in (event.control.value or "") if c.isdigit())[:11]
        if len(digits) > 6:
            split = 7 if len(digits) > 10 else 6
            event.control.value = f"({digits[:2]}) {digits[2:split]}-{digits[split:]}"
        elif len(digits) > 2:
            event.control.value = f"({digits[:2]}) {digits[2:]}"
        else:
            event.control.value = digits
        page.update()

    phone.on_change = format_phone
    search.on_change = lambda event: refresh(reset=True)
    filter_role.on_select = lambda event: refresh(reset=True)
    previous.on_click = change_page(-1)
    next_button.on_click = change_page(1)
    cancel_edit.on_click = clear_form
    submit.on_click = submit_user

    form = ft.Container(col={"xs": 12, "lg": 4}, content=ft.Container(
        content=ft.Column([
            heading, ft.Text("Preencha os dados para criar um acesso", size=11, color=muted),
            name, phone, email, ft.Text("Gênero", size=12, weight=ft.FontWeight.W_600),
            gender, ft.Row([role]), password, message, submit, cancel_edit,
        ], spacing=12, horizontal_alignment=ft.CrossAxisAlignment.STRETCH),
        bgcolor="white", padding=18, border_radius=10, border=ft.Border.all(1, "#DDE3E1"),
    ))
    listing = ft.Container(col={"xs": 12, "lg": 8}, content=ft.Container(
        content=ft.Column([
            ft.Text("Usuários do Sistema", size=17, weight=ft.FontWeight.W_600, color=text),
            ft.Row([search, filter_role, count], wrap=True, spacing=12,
                   alignment=ft.MainAxisAlignment.SPACE_BETWEEN),
            ft.Row([table], scroll=ft.ScrollMode.ALWAYS),
            ft.Row([position, ft.Row([previous, next_button], spacing=4)],
                   wrap=True, alignment=ft.MainAxisAlignment.SPACE_BETWEEN),
        ], spacing=14),
        bgcolor="white", padding=18, border_radius=10, border=ft.Border.all(1, "#DDE3E1"),
    ))
    topbar = ft.Container(content=ft.Row([
        ft.Column([ft.Text("Cadastro de Usuários", size=20, weight=ft.FontWeight.BOLD, color="#1E5141"),
                   ft.Text("Gerencie acessos e permissões da equipe.", size=11, color=muted)], spacing=2),
        ft.Row([ft.Icon(ft.Icons.ACCOUNT_CIRCLE, color=green), ft.Text(actor_name, size=12)], tight=True),
    ], alignment=ft.MainAxisAlignment.SPACE_BETWEEN, wrap=True),
        bgcolor="white", padding=18, border=ft.Border.only(bottom=ft.BorderSide(1, "#DDE3E1")))
    refresh()
    return ft.Container(content=ft.Column([
        topbar, ft.Container(content=ft.Column([ft.ResponsiveRow([form, listing], spacing=16, run_spacing=16)],
                                               scroll=ft.ScrollMode.AUTO), padding=20, expand=True),
    ], spacing=0, expand=True, horizontal_alignment=ft.CrossAxisAlignment.STRETCH),
        bgcolor="#F2F6F4", expand=True)
