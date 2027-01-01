import sqlite3
from datetime import date
from pathlib import Path

import flet as ft
from dashboard import LOW_STOCK_LIMIT, format_currency
from products import Product, import_products_csv, list_products, save_product, set_product_active


def display_expiry(value: str) -> str:
    if not value:
        return "—"
    try:
        return date.fromisoformat(value).strftime("%d/%m/%Y")
    except ValueError:
        return value


def build_products_page(page: ft.Page, db_path: Path, actor_name: str, picker: ft.FilePicker) -> ft.Container:
    green, muted = "#24684F", "#65716C"
    selected: Product | None = None
    page_number = 0
    page_size = 7
    name = ft.TextField(label="Produto", hint_text="Nome do produto", dense=True, text_size=13)
    category = ft.TextField(label="Categoria (opcional)", dense=True, text_size=13)
    field_padding = ft.Padding.symmetric(horizontal=8, vertical=10)
    field_label = ft.TextStyle(size=12)
    price = ft.TextField(label="Valor (R$)", dense=True, text_size=13, expand=True,
                         content_padding=field_padding, label_style=field_label)
    quantity = ft.TextField(label="Qtd.", dense=True, text_size=13, expand=True,
                            content_padding=field_padding, label_style=field_label)
    expiry = ft.Text("Nenhuma data selecionada", size=12, color=muted)
    expiry_value = ""
    heading = ft.Text("Novo Produto", size=17, weight=ft.FontWeight.W_600)
    message = ft.Text("", size=12, color="#B3443D", visible=False)
    search = ft.TextField(hint_text="Buscar produto ou código", prefix_icon=ft.Icons.SEARCH,
                          dense=True, text_size=12, width=260)
    category_filter = ft.Dropdown(value="", width=185, dense=True, text_size=12)
    status_filter = ft.Dropdown(value="active", width=145, dense=True, text_size=12, options=[
        ft.DropdownOption(key="active", text="Ativos"), ft.DropdownOption(key="inactive", text="Inativos")])
    order = ft.Dropdown(value="name", width=145, dense=True, text_size=12, options=[
        ft.DropdownOption(key="name", text="Nome"), ft.DropdownOption(key="code", text="Código"),
        ft.DropdownOption(key="stock", text="Estoque")])
    table = ft.DataTable(
        columns=[ft.DataColumn(label=ft.Text(label, size=11)) for label in
                 ("Cód.", "Produto", "Categoria", "Valor Unit.", "Estoque", "Validade", "Ações")],
        rows=[], heading_row_color="#F3F6F4", heading_row_height=40,
        data_row_min_height=55, data_row_max_height=55, column_spacing=18)
    count = ft.Text("", size=12, color=muted)
    position = ft.Text("", size=11, color=muted)
    previous, next_button = ft.TextButton("Anterior"), ft.TextButton("Próximo")
    submit = ft.FilledButton("Cadastrar Produto", icon=ft.Icons.ADD, bgcolor=green, color="white")
    cancel_edit = ft.TextButton("Cancelar edição", visible=False)

    def show_message(value: str, error: bool = True):
        message.value, message.visible = value, bool(value)
        message.color = "#B3443D" if error else green

    def clear_form(_event=None):
        nonlocal selected, expiry_value
        selected, expiry_value = None, ""
        name.value = category.value = price.value = quantity.value = ""
        expiry.value = "Nenhuma data selecionada"
        heading.value, submit.content = "Novo Produto", "Cadastrar Produto"
        cancel_edit.visible = False
        show_message("")
        page.update()

    def edit(product: Product):
        def handler(_event):
            nonlocal selected, expiry_value
            selected = product
            name.value, category.value = product.name, product.category
            price.value, quantity.value = str(product.price), str(product.quantity)
            expiry_value = product.expiry
            expiry.value = display_expiry(product.expiry) if product.expiry else "Nenhuma data selecionada"
            heading.value, submit.content = "Editar Produto", "Salvar alterações"
            cancel_edit.visible = True
            show_message("")
            page.update()
        return handler

    def toggle(product: Product):
        def handler(_event):
            action = "Desativar" if product.active else "Reativar"
            def confirm(_event):
                try:
                    set_product_active(db_path, product.id, not product.active)
                except (sqlite3.Error, ValueError) as exc:
                    page.pop_dialog()
                    show_message(f"Não foi possível alterar o status: {exc}")
                    page.update()
                    return
                page.pop_dialog()
                if selected and selected.id == product.id:
                    clear_form()
                if refresh():
                    show_message("Status atualizado.", False)
                page.update()
            page.show_dialog(ft.AlertDialog(
                title=ft.Text(f"{action} produto"),
                content=ft.Text(f"{action} {product.name}? O histórico das vendas será preservado."),
                actions=[ft.TextButton("Cancelar", on_click=lambda event: page.pop_dialog()),
                         ft.TextButton(action, on_click=confirm)]))
        return handler

    def refresh(_event=None, reset=False):
        nonlocal page_number
        if reset:
            page_number = 0
        try:
            active = status_filter.value == "active"
            all_products = list_products(db_path, active=active)
            categories = sorted({product.category for product in all_products if product.category}, key=str.casefold)
            category_filter.options = [ft.DropdownOption(key="", text="Todas as categorias")] + [
                ft.DropdownOption(key=value, text=value) for value in categories]
            if category_filter.value not in [""] + categories:
                category_filter.value = ""
            products = list_products(db_path, search.value or "", category_filter.value or "",
                                     active, order.value or "name")
            page_number = min(page_number, max(0, (len(products) - 1) // page_size))
            shown = products[page_number * page_size:(page_number + 1) * page_size]
            table.rows = [ft.DataRow(cells=[
                ft.DataCell(ft.Text(str(product.id), size=11)),
                ft.DataCell(ft.Text(product.name, size=11)),
                ft.DataCell(ft.Text(product.category or "—", size=11)),
                ft.DataCell(ft.Text(format_currency(product.price), size=11)),
                ft.DataCell(ft.Column([
                    ft.Text(f"{product.quantity} un", size=11),
                    ft.Text("Estoque baixo" if product.quantity <= LOW_STOCK_LIMIT else "Em estoque",
                            color="#A47408" if product.quantity <= LOW_STOCK_LIMIT else green, size=10),
                ], spacing=0, alignment=ft.MainAxisAlignment.CENTER)),
                ft.DataCell(ft.Text(display_expiry(product.expiry), size=11)),
                ft.DataCell(ft.Row([
                    ft.IconButton(icon=ft.Icons.EDIT_OUTLINED, icon_size=17, tooltip="Editar",
                                  disabled=not product.active, on_click=edit(product)),
                    ft.IconButton(icon=ft.Icons.DELETE_OUTLINE if product.active else ft.Icons.RESTORE,
                                  icon_size=17, tooltip="Desativar" if product.active else "Reativar",
                                  on_click=toggle(product)),
                ], spacing=0)),
            ]) for product in shown]
            count.value = f"Total: {len(products)} produtos"
            start = page_number * page_size + 1 if products else 0
            position.value = f"Exibindo {start}-{page_number * page_size + len(shown)} de {len(products)}"
            previous.disabled = page_number == 0
            next_button.disabled = (page_number + 1) * page_size >= len(products)
        except (sqlite3.Error, ValueError) as exc:
            table.rows = []
            count.value = position.value = ""
            show_message(f"Não foi possível carregar os produtos: {exc}")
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

    def submit_product(_event):
        try:
            save_product(db_path, selected.id if selected else None, name.value or "", category.value or "",
                         price.value or "", quantity.value or "", expiry_value,
                         selected.quantity if selected else None)
        except (sqlite3.Error, ValueError, OverflowError) as exc:
            show_message(str(exc))
            page.update()
            return
        clear_form()
        if refresh(reset=True):
            show_message("Produto salvo com sucesso.", False)
        page.update()

    def date_changed(event):
        nonlocal expiry_value
        if event.control.value:
            expiry_value = event.control.value.strftime("%Y-%m-%d")
            expiry.value = event.control.value.strftime("%d/%m/%Y")
            page.update()

    async def import_csv(_event):
        try:
            files = await picker.pick_files(dialog_title="Importar produtos",
                                            file_type=ft.FilePickerFileType.CUSTOM,
                                            allowed_extensions=["csv"])
            if not files:
                return
            if not files[0].path:
                raise ValueError("Não foi possível acessar o arquivo selecionado.")
            count_imported = import_products_csv(db_path, Path(files[0].path).read_bytes())
        except (OSError, sqlite3.Error, ValueError, OverflowError) as exc:
            show_message(f"Não foi possível importar: {exc}")
            page.update()
            return
        if refresh(reset=True):
            show_message(f"{count_imported} produto(s) importado(s).", False)
        page.update()

    search.on_change = lambda event: refresh(reset=True)
    category_filter.on_select = status_filter.on_select = order.on_select = lambda event: refresh(reset=True)
    previous.on_click, next_button.on_click = change_page(-1), change_page(1)
    submit.on_click, cancel_edit.on_click = submit_product, clear_form
    date_button = ft.OutlinedButton("Selecionar data", icon=ft.Icons.CALENDAR_MONTH,
                                    on_click=lambda event: page.show_dialog(ft.DatePicker(on_change=date_changed)))
    form = ft.Container(col={"xs": 12, "lg": 4}, content=ft.Container(content=ft.Column([
        heading, ft.Text("Preencha as informações para adicionar ao estoque", size=11, color=muted),
        ft.Text("O código interno é gerado automaticamente.", size=11, color=muted),
        name, category, ft.Row([price, quantity]), ft.Text("Data de validade", size=12),
        ft.Row([date_button, expiry], wrap=True), message, submit, cancel_edit,
        ft.Text("CSV UTF-8 separado por ponto e vírgula: produto;categoria;valor_unitario;quantidade;validade "
                "(AAAA-MM-DD).", size=10, color=muted),
    ], spacing=12, horizontal_alignment=ft.CrossAxisAlignment.STRETCH),
        bgcolor="white", padding=18, border_radius=10, border=ft.Border.all(1, "#DDE3E1")))
    listing = ft.Container(col={"xs": 12, "lg": 8}, content=ft.Container(content=ft.Column([
        ft.Text("Produtos Cadastrados", size=17, weight=ft.FontWeight.W_600),
        ft.Row([category_filter, status_filter, order, count], wrap=True, spacing=10),
        ft.Row([table], scroll=ft.ScrollMode.ALWAYS),
        ft.Row([position, ft.Row([previous, next_button], spacing=4)], wrap=True,
               alignment=ft.MainAxisAlignment.SPACE_BETWEEN),
    ], spacing=14), bgcolor="white", padding=18, border_radius=10, border=ft.Border.all(1, "#DDE3E1")))
    topbar = ft.Container(content=ft.Row([
        ft.Column([ft.Text("Cadastro de Produtos", size=20, weight=ft.FontWeight.BOLD, color="#1E5141"),
                   ft.Text("Adicione e gerencie produtos no estoque.", size=11, color=muted)], spacing=2),
        search, ft.OutlinedButton("Importar CSV", icon=ft.Icons.ADD, on_click=import_csv),
        ft.Row([ft.Icon(ft.Icons.ACCOUNT_CIRCLE, color=green), ft.Text(actor_name, size=12)], tight=True),
    ], alignment=ft.MainAxisAlignment.SPACE_BETWEEN, wrap=True),
        bgcolor="white", padding=18, border=ft.Border.only(bottom=ft.BorderSide(1, "#DDE3E1")))
    refresh()
    return ft.Container(content=ft.Column([
        topbar, ft.Container(content=ft.Column([ft.ResponsiveRow([form, listing], spacing=16, run_spacing=16)],
                                               scroll=ft.ScrollMode.AUTO), padding=20, expand=True),
    ], spacing=0, expand=True, horizontal_alignment=ft.CrossAxisAlignment.STRETCH),
        bgcolor="#F2F6F4", expand=True)
