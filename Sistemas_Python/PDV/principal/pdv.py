import flet as ft
import sqlite3
import json
import unidecode
import datetime
import csv
from decimal import Decimal
import pandas as pd
import matplotlib.pyplot as plt
import subprocess
import sys
from contextlib import closing
from pathlib import Path
from analytics_view import build_analytics_page
from dashboard import LOW_STOCK_LIMIT, ensure_sale_columns, format_currency, load_dashboard, save_sale_items
from pdv_utils import calculate_total, parse_money
from pdv_utils import validate_cpf as validate_cpf_value
from users import ensure_user_status
from users_view import build_users_page
from products_view import build_products_page
from ui_layout import responsive_table

BASE_DIR = Path(__file__).resolve().parent.parent
DB_PATH = BASE_DIR / "db" / "cadastrosU.db"
TEMP_USER_PATH = BASE_DIR / "temp_user_info.json"
IMG_DIR = BASE_DIR / "img"

class App:
    def  __init__(self, page: ft.Page):
        page.theme_mode = ft.ThemeMode.LIGHT
        self.page = page
        self.page.title = "SuperMarket"
        # Centralizar a janela na tela
        self.page.padding = 0
        self.page.window.resizable = True
        self.page.window.on_event = self.on_window_event
        self.page.window.min_width = 760
        self.page.window.min_height = 650
        self.page.bgcolor = "#F3F7F4"
        self.background_image = None
        self.current_page = None  # Armazenará a página atualmente visível
        self.sale_in_progress = False

        # Ler as informações do usuário do arquivo temporário
        if not TEMP_USER_PATH.exists():
            raise FileNotFoundError(f"Informacoes temporarias nao encontradas: {TEMP_USER_PATH}")
        with open(TEMP_USER_PATH, "r", encoding="utf-8") as temp_file:
            user_info = json.load(temp_file)
        self.user_info = user_info
        self.is_admin = user_info["grau"] == "Admin"
        ensure_sale_columns(DB_PATH)
        ensure_user_status(DB_PATH)
        self.analytics_picker = ft.FilePicker()
        self.page.services.append(self.analytics_picker)

        # Barra de aplicativos com menu
        menu_items = [
            ft.PopupMenuItem(content=ft.Text("PDV"), icon=ft.Icons.MONETIZATION_ON, on_click=self.show_pdv),
            ft.PopupMenuItem(content=ft.Text("Home"), icon=ft.Icons.HOME, on_click=self.show_home),
            ft.PopupMenuItem(content=ft.Text("Sair"), icon=ft.Icons.CLOSE, on_click=self.closepdv)
        ]

        if self.is_admin:
            menu_items.extend([
                ft.PopupMenuItem(content=ft.Text("Dashboard"), icon=ft.Icons.DASHBOARD, on_click=self.show_dashboard),
                ft.PopupMenuItem(content=ft.Text("Cadastro Usuário"), icon=ft.Icons.APP_REGISTRATION, on_click=self.show_cadastro_usuario),
                ft.PopupMenuItem(content=ft.Text("Cadastro Produto"), icon=ft.Icons.APP_REGISTRATION, on_click=self.show_cadastro_produto),
                ft.PopupMenuItem(content=ft.Text("Vendas"), icon=ft.Icons.SELL, on_click=self.show_vendas)
            ])
        # Barra de aplicativos com menu
        self.appbar = ft.AppBar(
            leading=ft.Icon(ft.Icons.SHOPPING_BAG, color="white"),
            leading_width=50,
            title=ft.Text("SuperMarket", color="white", weight=ft.FontWeight.BOLD),
            center_title=False,
            bgcolor="#194C39",
            actions=[ft.PopupMenuButton(items=menu_items, icon_color="white", tooltip="Menu")],
        )

        # Mostra a página inicial ao iniciar o aplicativo
        self.show_home(None)

    #MOSTRAR AS PAGINAS DE FORMA CORRETA
    def on_window_event(self, event):
        if event.type == ft.WindowEventType.CLOSE and self.sale_in_progress:
            self.can_leave_sale()

    def can_leave_sale(self):
        if not self.sale_in_progress:
            return True
        self.page.show_dialog(ft.AlertDialog(
            title=ft.Text("Venda em andamento"),
            content=ft.Text("Conclua ou cancele a venda antes de sair do caixa."),
            actions=[ft.TextButton("Continuar venda", on_click=lambda e: self.page.pop_dialog())],
        ))
        return False

    def show_pdv(self, e):
        if not self.can_leave_sale():
            return
        self.hide_background_image()
        if self.current_page:
            self.page.controls.remove(self.current_page)  # Remove a página atual
            self.current_page.visible = False  # Esconde a página atual, se existir
        self.current_page = self.create_home_page(cash=True)
        self.page.appbar = None
        self.page.add(self.current_page)
        self.page.update()

    async def closepdv(self, e):
        if not self.can_leave_sale():
            return
        script_path = BASE_DIR / "login.py"
        subprocess.Popen([sys.executable, str(script_path)], cwd=BASE_DIR)
        await self.page.window.close()
    
    def show_cadastro_usuario(self, e):
        if not self.is_admin:
            return
        if not self.can_leave_sale():
            return
        self.hide_background_image()
        if self.current_page:
            self.page.controls.remove(self.current_page)  # Remove a página atual
            self.current_page.visible = False
        self.current_page = self.create_home_page(users=True)
        self.page.appbar = None
        self.page.add(self.current_page)
        self.page.update()

    def show_cadastro_produto(self, e):
        if not self.is_admin:
            return
        if not self.can_leave_sale():
            return
        self.hide_background_image()
        if self.current_page:
            self.page.controls.remove(self.current_page)  # Remove a página atual
            self.current_page.visible = False
        self.current_page = self.create_home_page(products=True)
        self.page.appbar = None
        self.page.add(self.current_page)
        self.page.update()

    def show_vendas(self, e):
        if not self.can_leave_sale():
            return
        self.hide_background_image()
        if self.current_page:
            self.page.controls.remove(self.current_page)  # Remove a página atual
            self.current_page.visible = False
        self.current_page = self.create_home_page(reports=True)
        self.page.appbar = None
        self.page.add(self.current_page)
        self.page.update()

    def show_home(self, e):
        self.show_landing(False)

    def show_dashboard(self, e):
        if self.is_admin:
            self.show_landing(True)

    def show_landing(self, analytics):
        if not self.can_leave_sale():
            return
        if self.current_page:
            self.page.controls.remove(self.current_page)  # Remove a página atual
            self.current_page.visible = False  # Esconde a página atual, se existir
            self.current_page = None
        if self.background_image in self.page.controls:
            self.page.controls.remove(self.background_image)
        self.background_image = self.create_home_page(analytics)
        self.page.appbar = None
        self.page.controls.append(self.background_image)
        self.page.update()

    def hide_background_image(self):
        if self.background_image in self.page.controls:
            self.page.controls.remove(self.background_image)
        self.page.appbar = self.appbar
        self.page.update()

    def create_analytics_page(self, sidebar):
        return build_analytics_page(self.page, sidebar, DB_PATH,
                                    str(self.user_info.get("nome") or "Usuário"),
                                    self.analytics_picker)

    def create_home_page(self, analytics=False, cash=False, users=False, products=False, reports=False):
        verde = "#24684F"
        texto = "#142032"
        secundario = "#59636D"
        nome = self.user_info.get("nome") or "Usuário"

        def nav_item(label, icon, action, selected=False, disabled=False):
            return ft.Container(
                content=ft.Row(
                    [ft.Icon(icon, size=20, color="#E3F3EB"), ft.Text(label, size=13, color="#F1FAF5")],
                    spacing=12,
                    vertical_alignment=ft.CrossAxisAlignment.CENTER,
                ),
                padding=10,
                border_radius=8,
                bgcolor="#2E7259" if selected else None,
                on_click=action,
                disabled=disabled,
                opacity=0.5 if disabled else 1,
                tooltip="Ainda não disponível" if disabled else label,
            )

        nav: list[ft.Control] = [
            nav_item("Início", ft.Icons.HOME_OUTLINED, self.show_home, selected=not analytics and not cash and not users and not products and not reports),
            nav_item("Dashboard", ft.Icons.DASHBOARD_OUTLINED, self.show_dashboard,
                     selected=analytics, disabled=not self.is_admin),
            nav_item("PDV / Caixa", ft.Icons.SHOPPING_CART_OUTLINED, self.show_pdv, selected=cash),
        ]
        if self.is_admin:
            nav.extend([
                nav_item("Produtos", ft.Icons.INVENTORY_2_OUTLINED, self.show_cadastro_produto, selected=products),
                nav_item("Usuários", ft.Icons.PEOPLE_OUTLINED, self.show_cadastro_usuario, selected=users),
                nav_item("Relatórios", ft.Icons.BAR_CHART, self.show_vendas, selected=reports),
            ])
        nav.append(nav_item("Configurações", ft.Icons.SETTINGS_OUTLINED, None, disabled=True))
        sidebar = ft.Container(
            width=200,
            bgcolor="#1E5141",
            padding=14,
            content=ft.Column(
                [
                    ft.Container(
                        content=ft.Row(
                            [ft.Icon(ft.Icons.SHOPPING_CART, color="white", size=22),
                             ft.Text("SuperMarket", size=18, weight=ft.FontWeight.BOLD, color="white")],
                            spacing=8,
                        ),
                        padding=ft.Padding.symmetric(vertical=12, horizontal=4),
                    ),
                    ft.Divider(color="#477263", height=12),
                    ft.Column(nav, spacing=4, scroll=ft.ScrollMode.AUTO, expand=True),
                    ft.Container(
                        content=ft.Row(
                            [
                                ft.Icon(ft.Icons.ACCOUNT_CIRCLE, color="#D9F0E3", size=30),
                                ft.Column(
                                    [ft.Text(str(nome), color="white", size=12, weight=ft.FontWeight.BOLD),
                                     ft.Text(str(self.user_info["grau"]), color="#C6E0D3", size=11)],
                                    spacing=2, expand=True,
                                ),
                                ft.IconButton(icon=ft.Icons.LOGOUT, icon_color="white", tooltip="Sair", on_click=self.closepdv),
                            ],
                            spacing=6,
                        ),
                        bgcolor="#2C6D56", border=ft.Border.all(1, "#4B8871"), border_radius=8, padding=8,
                    ),
                ],
                spacing=8,
                expand=True,
            ),
        )

        if reports:
            return ft.Container(content=ft.Row([
                sidebar, self.create_vendas_page()
            ], spacing=0, expand=True), expand=True)
        if products:
            return ft.Container(content=ft.Row([
                sidebar, self.create_cadastro_produto_page()
            ], spacing=0, expand=True), expand=True)
        if users:
            return ft.Container(content=ft.Row([
                sidebar, self.create_cadastro_usuario_page()
            ], spacing=0, expand=True), expand=True)
        if cash:
            return self.create_pdv_page(sidebar)
        if analytics:
            return self.create_analytics_page(sidebar)

        def quick_action(title, subtitle, icon, action, primary=False):
            return ft.Container(
                col={"xs": 12, "sm": 6, "xl": 3},
                content=ft.Container(
                    content=ft.Row(
                        [
                            ft.Container(
                                content=ft.Icon(icon, size=21, color=verde if primary else "white"),
                                bgcolor="white" if primary else verde, border_radius=7, padding=9,
                            ),
                            ft.Column(
                                [ft.Text(title, size=13, weight=ft.FontWeight.W_600, color="white" if primary else texto),
                                 ft.Text(subtitle, size=11, color="#D5EBDF" if primary else secundario)],
                                spacing=3, expand=True,
                            ),
                        ],
                        spacing=12, vertical_alignment=ft.CrossAxisAlignment.CENTER,
                    ),
                    bgcolor=verde if primary else "white",
                    border=ft.Border.all(1, verde if primary else "#DDE3E1"),
                    border_radius=9, padding=16, height=96, on_click=action,
                ),
            )

        actions: list[ft.Control] = [quick_action("Abrir PDV", "Iniciar novas vendas", ft.Icons.SHOPPING_CART_OUTLINED, self.show_pdv, True)]
        if self.is_admin:
            actions.extend([
                quick_action("Cadastrar Produto", "Adicionar ao estoque", ft.Icons.ADD, self.show_cadastro_produto),
                quick_action("Novo Usuário", "Criar acesso para equipe", ft.Icons.PERSON_ADD_OUTLINED, self.show_cadastro_usuario),
                quick_action("Ver Relatórios", "Vendas e faturamento", ft.Icons.BAR_CHART, self.show_vendas),
            ])

        greeting = ft.Column(
            [
                ft.Text(f"Olá, {nome} 👋", size=18, weight=ft.FontWeight.BOLD, color=texto),
                ft.Text("Bem-vindo ao sistema de vendas SuperMarket", size=11, color=secundario),
            ],
            spacing=2,
            width=300,
        )
        current_date = ft.Container(
            content=ft.Row(
                [ft.Icon(ft.Icons.CALENDAR_TODAY_OUTLINED, size=15, color=texto),
                 ft.Text(datetime.date.today().strftime("%d/%m/%Y"), size=12, color=texto)],
                spacing=8, tight=True,
            ),
            padding=9, border=ft.Border.all(1, "#DDE3E1"), border_radius=8, bgcolor="white",
        )
        sales_table = ft.DataTable(
            columns=[ft.DataColumn(label=ft.Text(label, size=11, color=texto)) for label in
                     ("ID da Venda", "Horário", "Cliente / CPF", "Itens", "Total", "Forma de Pagamento", "Status")],
            rows=[], heading_row_color="#F3F6F4", column_spacing=28,
            heading_row_height=40, data_row_min_height=44, data_row_max_height=44,
        )
        feedback = ft.Text("", size=12, color="#AF3933", visible=False)
        search = ft.TextField(
            hint_text="Buscar vendas por nº, CPF ou produto...",
            prefix_icon=ft.Icons.SEARCH, text_size=12, width=300, dense=True,
            border_radius=8, border_color="#DDE3E1",
        )

        def update_rows(data):
            rows = []
            for sale in data.recent_sales:
                status_color = "#E0F5E9" if sale.status == "Pago" else "#FDECE9"
                status_text = "#24684F" if sale.status == "Pago" else "#9F433B"
                values = [
                    f"#{sale.id:06d}", sale.time[:5] if sale.time else "—",
                    sale.customer or "Consumidor Final",
                    f"{sale.item_count} itens" if sale.item_count is not None else "—",
                    format_currency(sale.total), sale.payment or "—",
                ]
                cells = [ft.DataCell(ft.Text(value, size=11, color=texto)) for value in values]
                cells.append(ft.DataCell(ft.Container(
                    content=ft.Text(sale.status, size=10, color=status_text),
                    bgcolor=status_color, border_radius=12,
                    padding=ft.Padding.symmetric(horizontal=8, vertical=4),
                )))
                rows.append(ft.DataRow(cells=cells))
            sales_table.rows = rows

        def search_sales(_event):
            try:
                result = load_dashboard(DB_PATH, datetime.date.today(), search.value)
                update_rows(result)
                feedback.value = "Nenhuma venda encontrada." if not result.recent_sales else ""
                feedback.color = secundario
                feedback.visible = not result.recent_sales
            except (sqlite3.Error, ValueError) as exc:
                feedback.value = f"Não foi possível buscar as vendas: {exc}"
                feedback.color = "#AF3933"
                feedback.visible = True
            self.page.update()

        search.on_submit = search_sales
        top_controls: list[ft.Control] = [greeting]
        if self.is_admin:
            top_controls.append(search)
        top_controls.append(current_date)
        topbar = ft.Container(
            content=ft.Row(
                top_controls, spacing=16, run_spacing=12, wrap=True,
                alignment=ft.MainAxisAlignment.SPACE_BETWEEN,
                vertical_alignment=ft.CrossAxisAlignment.CENTER,
            ),
            bgcolor="white", padding=ft.Padding.symmetric(horizontal=24, vertical=14),
            border=ft.Border.only(bottom=ft.BorderSide(1, "#E4E9E6")),
        )

        content: list[ft.Control] = [
            ft.Text("Ações Rápidas", size=17, weight=ft.FontWeight.W_600, color=texto),
            ft.ResponsiveRow(actions, spacing=16, run_spacing=12),
        ]
        if self.is_admin:
            try:
                data = load_dashboard(DB_PATH, datetime.date.today())
                update_rows(data)

                def metric(title: str, value: str, caption: str, icon: ft.IconData, color: str) -> ft.Container:
                    return ft.Container(
                        col={"xs": 12, "sm": 6, "lg": 4},
                        content=ft.Container(
                            content=ft.Column(
                                [
                                    ft.Row(
                                        [ft.Text(title, size=13, weight=ft.FontWeight.W_600, color=texto),
                                         ft.Icon(icon, color=color, size=23)],
                                        alignment=ft.MainAxisAlignment.SPACE_BETWEEN,
                                    ),
                                    ft.Text(value, size=24, weight=ft.FontWeight.BOLD, color=texto),
                                    ft.Text(caption, size=11, color=secundario),
                                ],
                                spacing=8,
                            ),
                            bgcolor="white", border=ft.Border.all(1, "#DDE3E1"),
                            border_radius=9, padding=18, height=145,
                        ),
                    )

                if data.previous_total:
                    difference = (data.sales_total - data.previous_total) * 100 / data.previous_total
                    sales_caption = f"{data.sales_count} transações · {difference:+.1f}% em relação a ontem"
                else:
                    sales_caption = f"{data.sales_count} transações · sem comparação com ontem"
                average = data.sales_total / data.sales_count if data.sales_count else data.sales_total
                metrics: list[ft.Control] = [
                    metric("Vendas Hoje", format_currency(data.sales_total), sales_caption, ft.Icons.PAYMENTS_OUTLINED, verde),
                    metric("Pedidos / Vendas", str(data.sales_count), f"Média de {format_currency(average)} por venda", ft.Icons.SHOPPING_BAG_OUTLINED, verde),
                    metric("Estoque Baixo", str(data.low_stock_count), f"Produtos com até {LOW_STOCK_LIMIT} unidades", ft.Icons.WARNING_AMBER, "#B64B43"),
                ]
                content.append(ft.ResponsiveRow(metrics, spacing=16, run_spacing=12))
                if not data.recent_sales:
                    feedback.value = "Nenhuma venda registrada."
                    feedback.color = secundario
                    feedback.visible = True
                content.append(
                    ft.Container(
                        content=ft.Column(
                            [
                                ft.Row(
                                    [ft.Text("Últimas Vendas", size=17, weight=ft.FontWeight.W_600, color=texto),
                                     ft.OutlinedButton("Ver todas as vendas", on_click=self.show_vendas)],
                                    alignment=ft.MainAxisAlignment.SPACE_BETWEEN,
                                ),
                                feedback,
                                responsive_table(self.page, sales_table, 700),
                            ],
                            spacing=14,
                        ),
                        bgcolor="white", padding=18, border=ft.Border.all(1, "#DDE3E1"), border_radius=9,
                    )
                )
            except (sqlite3.Error, ValueError) as exc:
                content.append(ft.Text(f"Não foi possível carregar o painel: {exc}", color="#AF3933"))

        main_panel = ft.Container(
            content=ft.Column(
                [
                    topbar,
                    ft.Container(
                        content=ft.Column(content, spacing=16, scroll=ft.ScrollMode.AUTO, expand=True),
                        padding=24, expand=True,
                    ),
                ],
                spacing=0, expand=True, horizontal_alignment=ft.CrossAxisAlignment.STRETCH,
            ),
            bgcolor="#F2F6F4", expand=True,
        )
        return ft.Container(
            content=ft.Row([sidebar, main_panel], spacing=0, expand=True),
            expand=True,
        )
    
    #CRIANDO A PAGINA PDV
    def create_pdv_page(self, sidebar=None):
        # Exemplo de criação da página PDV
        items = []

        def update_total():
            total = calculate_total(items, desconto_value.value)
            subtotal = calculate_total(items)
            subtotal_text.value = format_currency(subtotal)
            discount_text.value = format_currency(subtotal - total)
            total_text.value = format_currency(total)
            count_text.value = f"{len(items)} itens no carrinho"
            self.sale_in_progress = bool(items)
            self.page.window.prevent_close = self.sale_in_progress
            self.page.update()

        def adjust_stock(product_id, quantidade_delta):
            with closing(sqlite3.connect(DB_PATH)) as conn:
                with conn:
                    result = conn.execute(
                        "UPDATE Estoque SET Quantidade = Quantidade + ? "
                        "WHERE id = ? AND Quantidade + ? >= 0 AND (? >= 0 OR Ativo=1)",
                        (quantidade_delta, product_id, quantidade_delta, quantidade_delta),
                    )
                    if result.rowcount != 1:
                        raise ValueError("Produto não encontrado ou estoque insuficiente")

        def add_to_list(e):
            if Codigo.value and Produto.value and txt_valor.value and txt_number.value.isdigit():
                # Conecta ao banco de dados e insere os valores
                try:
                    qtd = int(txt_number.value)
                    if qtd <= 0:
                        raise ValueError("Quantidade invalida")
                    valor = parse_money(txt_valor.value)
                except ValueError as exc:
                    txt_valor.error = str(exc)
                    txt_number.error = "Informe uma quantidade inteira positiva"
                    self.page.update()
                    return

                try:
                    with closing(sqlite3.connect(DB_PATH)) as conn:
                        stock_product = conn.execute("SELECT Produto FROM Estoque WHERE id = ? AND Ativo=1", (Codigo.value,)).fetchone()
                    if stock_product is None or stock_product[0] != unidecode.unidecode(Produto.value).strip():
                        raise ValueError("Selecione um produto válido pela busca.")
                    adjust_stock(Codigo.value, -qtd)
                except (ValueError, sqlite3.Error) as exc:
                    def close_modal(e):
                        self.page.pop_dialog()
                    modal = ft.AlertDialog(
                        modal=True,
                        title=ft.Text(str(exc)),
                        actions=[ft.TextButton("OK", on_click=close_modal)],
                        actions_alignment=ft.MainAxisAlignment.END,
                    )
                    self.page.show_dialog(modal)
                    return

                items.append([Codigo.value, Produto.value, str(qtd), f"{valor:.2f}".replace(".", ",")])
                update_table()
                Codigo.value = ""
                Produto.value = ""
                txt_number.value = "1"
                txt_valor.value = ""
                txt_number.error = None
                txt_valor.error = None
                self.page.update()
                update_total()
            else:
                txt_number.error = "Preencha todos os campos"
                txt_valor.error = "Preencha todos os campos"
                self.page.update()
        
        def delete_item(index):
            def delete_click(e):
                item = items[index]
                try:
                    adjust_stock(item[0], int(item[2]))
                except (sqlite3.Error, ValueError) as exc:
                    self.page.show_dialog(ft.AlertDialog(title=ft.Text(f"Não foi possível remover o item: {exc}"),
                        actions=[ft.TextButton("OK", on_click=lambda event: self.page.pop_dialog())]))
                    return
                items.pop(index)
                update_table()
                update_total()

            return delete_click
        
        def edit_item(index):
            def edit_click(e):
                item = items[index]
                try:
                    adjust_stock(item[0], int(item[2]))
                except (sqlite3.Error, ValueError) as exc:
                    self.page.show_dialog(ft.AlertDialog(title=ft.Text(f"Não foi possível editar o item: {exc}"),
                        actions=[ft.TextButton("OK", on_click=lambda event: self.page.pop_dialog())]))
                    return
                Codigo.value, Produto.value, txt_number.value, txt_valor.value = item
                items.pop(index)
                update_table()
                update_total()
            return edit_click
        
        def update_table():
            rows = []
            for index, row in enumerate(items):
                row_color = "#FFFFFF" if index % 2 == 0 else "#F5F9F6"
                rows.append(ft.DataRow(
                    cells=[
                        ft.DataCell(ft.Text(cell, size=12, color=ft.Colors.BLACK)) for cell in row
                    ] + [ft.DataCell(ft.Text(format_currency(parse_money(row[2]) * parse_money(row[3])), size=12)),
                        ft.DataCell(
                            ft.Row(
                                controls=[
                                    ft.IconButton(icon=ft.Icons.DELETE, on_click=delete_item(index), icon_color="red"),
                                    ft.IconButton(icon=ft.Icons.EDIT, on_click=edit_item(index), icon_color="green")
                                ],
                                alignment=ft.MainAxisAlignment.CENTER
                            )
                        )
                    ],  
                    color=row_color
                ))
            data_grid.rows = rows
            self.page.update()

        def pagar(e):
            if not items:
                modal = ft.AlertDialog(
                    modal=True,
                    title=ft.Text("Adicione pelo menos um produto"),
                    actions=[ft.TextButton("OK", on_click=lambda event: self.page.pop_dialog())],
                )
                self.page.show_dialog(modal)
                return
            if cpf_value.value and not validate_cpf_value(cpf_value.value):
                cpf_value.error = "CPF inválido"
                self.page.update()
                return
            try:
                if cpf_value.value:
                    buscador(e)
                else:
                    desconto_value.value = "00.00%"
                update_total()
            except sqlite3.Error as exc:
                self.page.show_dialog(ft.AlertDialog(title=ft.Text(f"Não foi possível consultar o desconto: {exc}"),
                    actions=[ft.TextButton("OK", on_click=lambda event: self.page.pop_dialog())]))
                return
            def on_ok_click(e):
                if not selected_payment.value:
                    second_modal = ft.AlertDialog(
                        modal=True,
                        title=ft.Text("Selecione uma forma de pagamento"),
                        actions=[ft.TextButton("OK", on_click=lambda event: self.page.pop_dialog())],
                    )
                    self.page.show_dialog(second_modal)
                    self.page.update()
                    return
                # Mostrar outro modal com a opção de pagamento selecionada
                second_modal = ft.AlertDialog(
                    modal=True,
                    title=ft.Text("Confirmar Pagamento"),
                    content=ft.Text(f"Forma de Pagamento escolhida: {selected_payment.value}"),
                    actions=[
                        ft.TextButton("Prévia do comprovante", on_click=lambda e: gerar_nota_fiscal(second_modal)),
                        ft.TextButton("OK", on_click=lambda e: close_second_modal(second_modal)),
                    ],
                    actions_alignment=ft.MainAxisAlignment.END
                )
                self.page.show_dialog(second_modal)
            
            def gerar_nota_fiscal(e):
                # Obtém a data e hora atuais
                now = datetime.datetime.now()
                # Formata a data e hora como string
                data = now.strftime("%d/%m/%Y")
                hora = now.strftime("%H:%M")

                # Obtém os dados da compra
                User1 = caixa_value.value
                Cliente1 = cpf_value.value
                Valor1 = float(calculate_total(items, desconto_value.value))
                Data1 = data
                Estado1 = "A confirmar"

                # Cria uma tabela para exibir as compras
                compras_tabela = ft.DataTable(
                    columns=[
                        ft.DataColumn(label=ft.Text("Produto", size=18, font_family="Arial", color="black")),
                        ft.DataColumn(label=ft.Text("Quantidade", size=18, font_family="Arial", color="black")),
                        ft.DataColumn(label=ft.Text("Valor", size=18, font_family="Arial", color="black")),
                    ],
                    rows=[
                        ft.DataRow(
                            cells=[
                                ft.DataCell(ft.Text(item[1], size=18, font_family="Arial", color="black")),
                                ft.DataCell(ft.Text(str(item[2]), size=18, font_family="Arial", color="black")),
                                ft.DataCell(ft.Text(f"R$ {parse_money(item[3]):.2f}".replace(".", ","), size=18, font_family="Arial", color="black")),
                            ]
                        ) for item in items
                    ],
                )

                # Cria a nota fiscal
                nota_fiscal = ft.Column(
                    [
                        ft.Text("Número da Nota", size=24, font_family="Arial", color="black", text_align=ft.TextAlign.CENTER),
                        ft.Text(n_nota_label.value, size=24, font_family="Arial", color="black", text_align=ft.TextAlign.CENTER),
                        ft.Divider(thickness=2, color="black"),
                        ft.Row(
                            [
                                ft.Text("Data:", size=18, font_family="Arial", color="black"),
                                ft.Text(Data1, size=18, font_family="Arial", color="black"),
                            ],
                            alignment=ft.MainAxisAlignment.START,
                        ),
                        ft.Row(
                            [
                                ft.Text("Hora:", size=18, font_family="Arial", color="black"),
                                ft.Text(hora, size=18, font_family="Arial", color="black"),
                            ],
                            alignment=ft.MainAxisAlignment.START,
                        ),
                        ft.Row(
                            [
                                ft.Text("Caixa:", size=18, font_family="Arial", color="black"),
                                ft.Text(User1, size=18, font_family="Arial", color="black"),
                            ],
                            alignment=ft.MainAxisAlignment.START,
                        ),
                        ft.Row(
                            [
                                ft.Text("Cliente:", size=18, font_family="Arial", color="black"),
                                ft.Text(Cliente1, size=18, font_family="Arial", color="black"),
                            ],
                            alignment=ft.MainAxisAlignment.START,
                        ),
                        ft.Row(
                            [
                                compras_tabela
                            ],
                            alignment=ft.MainAxisAlignment.CENTER,
                            scroll=ft.ScrollMode.AUTO,
                        ),
                        ft.Row(
                            [
                                ft.Text("Valor Total:", size=18, font_family="Arial", color="black"),
                                ft.Text(f"R$ {Valor1:.2f}".replace(".", ","), size=18, font_family="Arial", color="black"),
                            ],
                            alignment=ft.MainAxisAlignment.START,
                        ),
                        ft.Row(
                            [
                                ft.Text("Estado:", size=18, font_family="Arial", color="black"),
                                ft.Text(Estado1, size=18, font_family="Arial", color="black"),
                            ],
                            alignment=ft.MainAxisAlignment.START,
                        ),
                        ft.Divider(thickness=2, color="black"),
                    ],
                    alignment=ft.MainAxisAlignment.CENTER,
                )

                # Exibe a nota fiscal na tela
                nota_fiscal_modal = ft.AlertDialog(
                    modal=True,
                    scrollable=True,
                    title=ft.Text("Prévia do comprovante (não fiscal)"),
                    content=nota_fiscal,
                    actions=[
                        ft.TextButton("OK", on_click=lambda e: close_second_modal(nota_fiscal_modal)),
                    ],
                    actions_alignment=ft.MainAxisAlignment.END
                )
                self.page.pop_dialog()
                self.page.show_dialog(nota_fiscal_modal)

            
            def close_second_modal(modal):
                payment_names = {"pix": "Pix", "dinheiro": "Dinheiro",
                                 "credito": "Cartão de Crédito", "debito": "Cartão de Débito"}
                payment = selected_payment.value
                if payment is None or payment not in payment_names:
                    raise ValueError("Forma de pagamento inválida")
                # Obtém a data e hora atuais
                now = datetime.datetime.now()
                # Formata a data e hora como string
                data = now.strftime("%Y-%m-%d")
                hora = now.strftime("%H:%M:%S")
                User1 = caixa_value.value
                Cliente1 = cpf_value.value
                Compras = [unidecode.unidecode(item[1]) for item in items]  # Pega todos os valores da coluna "Produto"
                Compras1 = json.dumps(Compras)
                total = calculate_total(items, desconto_value.value).quantize(Decimal("0.01"))
                Data1 = data
                Estado1 = "Pago"
                # Conecta ao banco de dados e insere os valores
                try:
                    with closing(sqlite3.connect(DB_PATH)) as conn:
                        with conn:
                            cursor = conn.execute(
                                "INSERT INTO Vendas (User, Cliente, Compras, Valor_Total, Data, Estado, "
                                "Horario, Forma_Pagamento, Quantidade_Itens) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
                                (User1, Cliente1, Compras1, float(total), Data1, Estado1, hora,
                                 payment_names[payment], sum(int(item[2]) for item in items)),
                            )
                            normalized_items = [[item[0], unidecode.unidecode(item[1]).strip(), item[2], item[3]]
                                                for item in items]
                            if cursor.lastrowid is None:
                                raise sqlite3.DatabaseError("Não foi possível obter o ID da venda")
                            save_sale_items(conn, cursor.lastrowid, normalized_items, total)
                except (sqlite3.Error, ValueError) as exc:
                    self.page.show_dialog(ft.AlertDialog(
                        title=ft.Text(f"Não foi possível registrar a venda: {exc}"),
                        actions=[ft.TextButton("OK", on_click=lambda event: self.page.pop_dialog())],
                    ))
                    return
                self.page.pop_dialog()
                Codigo.value = ""
                Produto.value = ""
                txt_number.value = "1"
                txt_valor.value = ""
                desconto_value.value = "00.00%"
                items.clear()
                update_table()
                update_total()
                n_nota_label.value = ids()
                cpf_value.value = ""
                self.page.update()

            on_ok_click(e)

        
        def cancelar(e):
            if not items:
                self.page.show_dialog(ft.AlertDialog(
                    title=ft.Text("Não há itens para cancelar"),
                    actions=[ft.TextButton("OK", on_click=lambda event: self.page.pop_dialog())],
                ))
                return

            def on_ok_click(e):
                # Mostrar outro modal com a opção de pagamento selecionada
                second_modal = ft.AlertDialog(
                    modal=True,
                    title=ft.Text("Confirmar Cancelamento"),
                    content=ft.Text(f"Sua Compra está sendo cancelada..."),
                    actions=[
                        ft.TextButton("OK", on_click=lambda e: close_second_modal(second_modal)),
                    ],
                    actions_alignment=ft.MainAxisAlignment.END
                )
                self.page.pop_dialog()
                self.page.show_dialog(second_modal)

            def close_second_modal(modal):
                # Obtém a data e hora atuais
                now = datetime.datetime.now()
                # Formata a data e hora como string
                data = now.strftime("%Y-%m-%d %H:%M:%S")
                User1 = caixa_value.value
                Cliente1 = cpf_value.value
                Compras = [unidecode.unidecode(item[1]) for item in items]   # Pega todos os valores da coluna "Produto"
                Compras1 = json.dumps(Compras)
                Valor1 = float(calculate_total(items, desconto_value.value))
                Data1 = data
                Estado1 = "Cancelado"
                # Conecta ao banco de dados e insere os valores
                try:
                    with closing(sqlite3.connect(DB_PATH)) as conn:
                        with conn:
                            for item in items:
                                result = conn.execute("UPDATE Estoque SET Quantidade = Quantidade + ? WHERE id = ?",
                                                      (int(item[2]), item[0]))
                                if result.rowcount != 1:
                                    raise ValueError(f"Produto não encontrado: {item[1]}")
                            conn.execute(
                                "INSERT INTO Vendas (User, Cliente, Compras, Valor_Total, Data, Estado, "
                                "Horario, Quantidade_Itens) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                                (User1, Cliente1, Compras1, Valor1, Data1, Estado1,
                                 now.strftime("%H:%M:%S"), sum(int(item[2]) for item in items)),
                            )
                except (sqlite3.Error, ValueError) as exc:
                    self.page.show_dialog(ft.AlertDialog(
                        title=ft.Text(f"Não foi possível cancelar a venda: {exc}"),
                        actions=[ft.TextButton("OK", on_click=lambda event: self.page.pop_dialog())],
                    ))
                    return
                self.page.pop_dialog()
                Codigo.value = ""
                Produto.value = ""
                txt_number.value = "1"
                txt_valor.value = ""
                desconto_value.value = "00.00%"
                items.clear()
                update_table()
                update_total()
                n_nota_label.value = ids()
                cpf_value.value = ""
                self.page.update()

            modal = ft.AlertDialog(
                modal=True,
                title=ft.Text("Você está cancelando sua compra!"),
                actions=[
                    ft.TextButton("OK", on_click=on_ok_click),
                ],
                actions_alignment=ft.MainAxisAlignment.END
            )
            self.page.show_dialog(modal)
        # Itens para PDV
        field_padding = ft.Padding.symmetric(horizontal=8, vertical=10)
        field_label = ft.TextStyle(size=11)
        Codigo = ft.TextField(label="Código", col={"xs": 6, "xl": 2}, color="#1F3029", text_size=12, dense=True,
                              label_style=field_label, content_padding=field_padding)
        Produto = ft.TextField(label="Produto", hint_text="Buscar pelo nome", col={"xs": 6, "xl": 4}, color="#1F3029",
                               text_size=12, dense=True, label_style=field_label, content_padding=field_padding)
        txt_number = ft.TextField(label="Qtd", value="1", text_align=ft.TextAlign.CENTER, col={"xs": 6, "xl": 1},
                                  color="#1F3029", text_size=12, dense=True,
                                  label_style=field_label, content_padding=field_padding)
        txt_valor = ft.TextField(label="Valor (R$)", text_align=ft.TextAlign.CENTER, col={"xs": 6, "xl": 2},
                                 color="#1F3029", text_size=12, dense=True,
                                 label_style=field_label, content_padding=field_padding)

        def find_product(e):
            term = (e.control.value or "").strip()
            if not term:
                e.control.error = "Informe código ou nome"
                self.page.update()
                return
            try:
                with closing(sqlite3.connect(DB_PATH)) as conn:
                    if e.control is Codigo:
                        products = conn.execute(
                            "SELECT id, Produto, Valor_Unitario FROM Estoque WHERE id = ? AND Ativo=1", (term,)
                        ).fetchall()
                    else:
                        products = conn.execute(
                            "SELECT id, Produto, Valor_Unitario FROM Estoque WHERE Ativo=1 AND Produto LIKE ? ORDER BY Produto LIMIT 30",
                            (f"%{unidecode.unidecode(term)}%",),
                        ).fetchall()
                if not products:
                    raise ValueError("Produto não encontrado")

                def choose(product):
                    Codigo.value = str(product[0])
                    Produto.value = product[1]
                    txt_valor.value = f"{parse_money(product[2]):.2f}".replace(".", ",")
                    Codigo.error = Produto.error = None
                    self.page.update()

                if len(products) == 1:
                    choose(products[0])
                else:
                    def select(product):
                        def handler(_event):
                            self.page.pop_dialog()
                            choose(product)
                        return handler
                    self.page.show_dialog(ft.AlertDialog(
                        title=ft.Text("Selecione o produto"), scrollable=True,
                        content=ft.Column([ft.TextButton(f"{p[0]} · {p[1]}", on_click=select(p))
                                           for p in products], tight=True),
                        actions=[ft.TextButton("Fechar", on_click=lambda event: self.page.pop_dialog())],
                    ))
            except (sqlite3.Error, ValueError) as exc:
                e.control.error = str(exc)
                self.page.update()

        Codigo.on_submit = find_product
        Produto.on_submit = find_product

        adicionar = ft.FilledButton(
            content=ft.Text("Adicionar", size=12, no_wrap=True),
            icon=ft.Icons.ADD,
            col={"xs": 12, "xl": 3},
            height=44,
            color="white",
            style=ft.ButtonStyle(
                shape=ft.RoundedRectangleBorder(radius=8)
            ),
            bgcolor="#246C4D",
            on_click=add_to_list
        )
        def ids():
            # Conecta ao banco de dados e obtém o último id
            conn = sqlite3.connect(DB_PATH)
            cursor = conn.cursor()
            cursor.execute("SELECT MAX(id) FROM Vendas")
            result = cursor.fetchone()
            conn.close()
            # Se result for None, significa que não há registros na tabela. Então, definimos id como 0.
            if result[0] is None:
                id = 0
            else:
                id = int(result[0])  # Certifique-se de que id seja um inteiro
            # Incrementa o id
            id1 = id + 1
            id1 = str(id1).zfill(12)
            return id1
        # Obtém a data e hora atuais
        now = datetime.datetime.now()
        # Formata a data e hora como string
        data = now.strftime("%d/%m/%Y")
        hora = now.strftime("%H:%M")
        # Define the contents of the labels
        n_nota = ft.Text(value="PRÓXIMA VENDA (PREV.)", size=11, weight=ft.FontWeight.BOLD, color="#64746B")
        n_nota_label = ft.Text(value=ids(), size=15, weight=ft.FontWeight.W_600, color="#1F3029")

        data_label = ft.Text(value="DATA", size=11, weight=ft.FontWeight.BOLD, color="#64746B")
        data_value = ft.Text(value=data, size=15, color="#1F3029")
        hora_label = ft.Text(value="HORA", size=11, weight=ft.FontWeight.BOLD, color="#64746B")
        hora_value = ft.Text(value=hora, size=15, color="#1F3029")

        cpf_label = ft.Text(value="CPF DO CLIENTE", size=11, weight=ft.FontWeight.BOLD, color="#64746B")
        
        def format_cpf(e):
            # Remove non-digit characters and limit to 11 characters
            raw_cpf = ''.join(filter(str.isdigit, e.control.value))[:11]

            # Format the CPF
            formatted_cpf = raw_cpf
            if len(raw_cpf) > 9:
                formatted_cpf = f"{raw_cpf[:3]}.{raw_cpf[3:6]}.{raw_cpf[6:9]}-{raw_cpf[9:11]}"
            elif len(raw_cpf) > 6:
                formatted_cpf = f"{raw_cpf[:3]}.{raw_cpf[3:6]}.{raw_cpf[6:]}"
            elif len(raw_cpf) > 3:
                formatted_cpf = f"{raw_cpf[:3]}.{raw_cpf[3:]}"
            e.control.value = formatted_cpf
            desconto_value.value = "00.00%"
            update_total()
            self.page.update()

        def validate_cpf(e):
            if e.control.value and not validate_cpf_value(e.control.value):
                cpf_value.error = "CPF inválido"
                self.page.update()
                return False
            cpf_value.error = None
            return True

        def buscador(e):
            with closing(sqlite3.connect(DB_PATH)) as conn:
                result = conn.execute("SELECT COUNT(*) FROM Vendas WHERE Cliente = ?", (cpf_value.value,)).fetchone()[0]
            if result >= 10:
                desconto_value.value = "10%"
            elif result >= 5:
                desconto_value.value = "5%"
            else:
                desconto_value.value = "00.00%"
            self.page.update()
        
        def on_blur_cpf(e):
            if validate_cpf(e) and cpf_value.value:
                try:
                    buscador(e)
                except sqlite3.Error as exc:
                    cpf_value.error = f"Não foi possível consultar o desconto: {exc}"
                    desconto_value.value = "00.00%"
            else:
                desconto_value.value = "00.00%"
            update_total()
            
        cpf_value = ft.TextField(
            hint_text="Digite seu CPF...",
            color="black",
            width=180,
            text_size=15,
            max_length=14,
            on_change=format_cpf,
            border_radius=8,
            dense=True,
            on_blur=on_blur_cpf
        )
        
        # Ler as informações do usuário do arquivo temporário
        if not TEMP_USER_PATH.exists():
            raise FileNotFoundError(f"Informacoes temporarias nao encontradas: {TEMP_USER_PATH}")
        with open(TEMP_USER_PATH, "r", encoding="utf-8") as temp_file:
            user_info = json.load(temp_file)
        
        caixa_label = ft.Text(value="CAIXA", size=11, weight=ft.FontWeight.BOLD, color="#64746B")
        caixa_value = ft.Text(value=str(user_info['id']), size=15, color="#1F3029")

        estado_label = ft.Text(value="PERFIL", size=11, weight=ft.FontWeight.BOLD, color="#64746B")
        estado_value = ft.Text(value=user_info['grau'], size=15, color="#1F3029")

        desconto_label = ft.Text(value="DESCONTO", size=11, weight=ft.FontWeight.BOLD, color="#64746B")
        desconto_value = ft.Text(value="00.00%", size=15, weight=ft.FontWeight.BOLD, color="#246C4D")
        # Create containers for each div with proper styling and spacing
        div1 = ft.Container(
            content=ft.Column([n_nota, n_nota_label], spacing=6, tight=True),
            width=140,
            padding=4
        )
        div2 = ft.Container(
            content=ft.Column([data_label, data_value], spacing=6, tight=True),
            width=110,
            padding=4
        )
        div3 = ft.Container(
            content=ft.Column([hora_label, hora_value], spacing=6, tight=True),
            width=65,
            padding=4
        )
        div4 = ft.Container(
        content=ft.Column(
            [cpf_label, cpf_value],
            spacing=6,
            tight=True,
        ),
        width=190,
        padding=4
        )
        div5 = ft.Container(
            content=ft.Column([caixa_label, caixa_value], spacing=6, tight=True),
            width=60,
            padding=4
        )
        div6 = ft.Container(
            content=ft.Column([estado_label, estado_value], spacing=6, tight=True),
            width=90,
            padding=4
        )
        div7 = ft.Container(
            content=ft.Column([desconto_label, desconto_value], spacing=6, tight=True),
            width=95,
            padding=4
        )
        # Create the main navigation container
        nave = ft.Container(
            content=ft.Row(
                [div1, div2, div3, div5, div4, div6, div7],
                    spacing=12,
                run_spacing=12,
                wrap=True,
                alignment=ft.MainAxisAlignment.START,
                vertical_alignment=ft.CrossAxisAlignment.START,
            ),
            alignment=ft.Alignment.TOP_LEFT,
            padding=15,
            bgcolor="white",
            border=ft.Border.all(1, "#DCE7DF"),
            border_radius=12,
        )

        # Definindo as colunas do DataGrid
        columns = [
            ft.DataColumn(label=ft.Text("Código", color=ft.Colors.BLACK)),
            ft.DataColumn(label=ft.Text("Produto", color=ft.Colors.BLACK)),
            ft.DataColumn(label=ft.Text("Quantidade", color=ft.Colors.BLACK)),
            ft.DataColumn(label=ft.Text("Valor Unitário", color=ft.Colors.BLACK)),
            ft.DataColumn(label=ft.Text("Subtotal", color=ft.Colors.BLACK)),
            ft.DataColumn(label=ft.Text("Ações", color=ft.Colors.BLACK))
        ]

        # Criando o DataGrid com as colunas definidas
        data_grid = ft.DataTable(
            columns=columns,
            rows=[],
            heading_row_color="#EAF3EC",
            heading_row_height=40,
            data_row_min_height=44, data_row_max_height=44,
            column_spacing=20,
            show_bottom_border=True,
        )

        linha1 = ft.ResponsiveRow(
            controls=[Codigo, Produto, txt_number, txt_valor, adicionar],
            alignment=ft.MainAxisAlignment.START,
            vertical_alignment=ft.CrossAxisAlignment.CENTER,
            spacing=8,
            run_spacing=12,
        )
        subtotal_text = ft.Text("R$ 0,00", color="#142032")
        discount_text = ft.Text("R$ 0,00", color="#142032")
        total_text = ft.Text("R$ 0,00", size=25, weight=ft.FontWeight.BOLD, color="#163E2D")
        count_text = ft.Text("0 itens no carrinho", size=12, color="#59636D")
        payment_cards = {}

        def set_payment(value):
            def select(_event):
                selected_payment.value = value
                update_payment(None)
            return select

        def update_payment(_event):
            for value, card in payment_cards.items():
                active = value == selected_payment.value
                card.bgcolor = "#EFF7F3" if active else "white"
                card.border = ft.Border.all(1, "#24684F" if active else "#DCE7DF")
            self.page.update()

        for value, label, icon in (
            ("dinheiro", "Dinheiro", ft.Icons.PAYMENTS_OUTLINED),
            ("credito", "Cartão de Crédito", ft.Icons.CREDIT_CARD),
            ("debito", "Cartão de Débito", ft.Icons.CREDIT_CARD),
            ("pix", "Pix", ft.Icons.PIX),
        ):
            payment_cards[value] = ft.Container(
                col=6, padding=8, border_radius=8, height=76,
                bgcolor="#EFF7F3" if value == "dinheiro" else "white",
                border=ft.Border.all(1, "#24684F" if value == "dinheiro" else "#DCE7DF"),
                content=ft.Column([
                    ft.Row([ft.Icon(icon, size=17, color="#24684F"),
                            ft.Radio(value=value, active_color="#24684F", tooltip=label)],
                           alignment=ft.MainAxisAlignment.SPACE_BETWEEN),
                    ft.Text(label, size=11, color="#142032"),
                ], spacing=0),
                on_click=set_payment(value),
            )
        selected_payment = ft.RadioGroup(
            value="dinheiro", content=ft.ResponsiveRow(list(payment_cards.values()), spacing=8, run_spacing=8),
            on_change=update_payment,
        )
        pagar_button = ft.FilledButton(
            content="Pagar",
            icon=ft.Icons.CHECK_CIRCLE_OUTLINE,
            height=46,
            color="white",
            bgcolor="#246C4D",
            style=ft.ButtonStyle(
                shape=ft.RoundedRectangleBorder(radius=5)
            ),
            on_click=pagar
        )
        cancelar_button = ft.FilledButton(
            content="Cancelar Venda",
            height=46,
            color="#984B43",
            bgcolor="#FBEDEA",
            style=ft.ButtonStyle(
                shape=ft.RoundedRectangleBorder(radius=5)
            ),
            on_click=cancelar
        )
        def money_row(label, value):
            return ft.Row([ft.Text(label, size=12, color="#59636D"), value],
                          alignment=ft.MainAxisAlignment.SPACE_BETWEEN)

        left = ft.Container(
            col={"xs": 12, "lg": 8},
            content=ft.Column([
                nave,
                ft.Container(
                    content=ft.Column([linha1, ft.Text("Digite o código ou nome e pressione Enter para buscar.",
                                                     size=11, color="#64746B")], spacing=6),
                    bgcolor="white", padding=16, border=ft.Border.all(1, "#DCE7DF"), border_radius=10,
                ),
                ft.Container(
                    content=ft.Column([
                        ft.Row([ft.Text("Itens no Carrinho", size=16, weight=ft.FontWeight.W_600),
                                count_text], alignment=ft.MainAxisAlignment.SPACE_BETWEEN),
                        ft.Row([data_grid], scroll=ft.ScrollMode.ALWAYS),
                    ], spacing=12),
                    bgcolor="white", padding=16, border=ft.Border.all(1, "#DCE7DF"), border_radius=10,
                ),
            ], spacing=16),
        )
        right = ft.Container(
            col={"xs": 12, "lg": 4},
            content=ft.Container(
                content=ft.Column([
                    ft.Text("Resumo da Venda", size=17, weight=ft.FontWeight.W_600, color="#142032"),
                    ft.Container(content=ft.Column([
                        money_row("Subtotal", subtotal_text),
                        money_row("Desconto", discount_text),
                    ], spacing=10), padding=12, bgcolor="#F3F6F4", border_radius=8),
                    ft.Text("Forma de Pagamento", size=13, weight=ft.FontWeight.W_600),
                    selected_payment,
                    ft.Container(content=ft.Column([
                        ft.Text("TOTAL A PAGAR", size=11, color="#142032"), total_text,
                    ], spacing=4), padding=12, bgcolor="#F0F7F3",
                        border=ft.Border.all(1, "#24684F"), border_radius=8),
                    pagar_button, cancelar_button,
                    ft.Text("O pagamento selecionado é registrado na venda.", size=11, color="#64746B"),
                ], spacing=14, horizontal_alignment=ft.CrossAxisAlignment.STRETCH),
                bgcolor="white", padding=18, border=ft.Border.all(1, "#DCE7DF"), border_radius=10,
            ),
        )
        topbar = ft.Container(
            content=ft.Row([
                ft.Text(f"PDV / Caixa — Caixa {caixa_value.value}", size=20, weight=ft.FontWeight.BOLD),
                ft.Text(f"Operador: {self.user_info.get('nome') or 'Usuário'}", size=12),
                ft.Text(f"Data: {data}  ·  Hora: {hora}", size=12),
            ], wrap=True, alignment=ft.MainAxisAlignment.SPACE_BETWEEN, spacing=12),
            padding=16, bgcolor="white", border=ft.Border.only(bottom=ft.BorderSide(1, "#DCE7DF")),
        )
        main = ft.Container(content=ft.Column([
            topbar,
            ft.Container(
                content=ft.Column([ft.ResponsiveRow([left, right], spacing=16, run_spacing=16)],
                                  scroll=ft.ScrollMode.AUTO),
                padding=20, expand=True,
            ),
        ], spacing=0, expand=True, horizontal_alignment=ft.CrossAxisAlignment.STRETCH),
            bgcolor="#F3F7F4", expand=True)
        if sidebar is None:
            return main
        return ft.Container(content=ft.Row([sidebar, main], spacing=0, expand=True), expand=True)

    #CRIANDO CADASTRO DE USUARIOS
    def create_cadastro_usuario_page(self):
        if not self.is_admin:
            raise PermissionError("Somente administradores podem gerenciar usuários")
        return build_users_page(self.page, DB_PATH, self.user_info["id"],
                                str(self.user_info.get("nome") or "Usuário"))
    
    #CRIANDO CADASTRO DE PRODUTOS
    def create_cadastro_produto_page(self):
        if not self.is_admin:
            raise PermissionError("Somente administradores podem gerenciar produtos")
        return build_products_page(self.page, DB_PATH, str(self.user_info.get("nome") or "Usuário"),
                                   self.analytics_picker)

    #CRIANDO CADASTRO DE VENDAS
    def create_vendas_page(self):
        # Conectar ao banco de dados
        conn = sqlite3.connect(DB_PATH)
        cursor = conn.cursor()

        # Executar a consulta
        cursor.execute("SELECT Valor_Total, Data, Estado FROM Vendas")
        vendas_data = cursor.fetchall()
        conn.close()

        # Salvar os dados em um arquivo CSV
        vendas_csv_path = BASE_DIR / "vendas_data.csv"
        with open(vendas_csv_path, mode='w', newline='', encoding='utf-8') as file:
            writer = csv.writer(file)
            writer.writerow(["Valor_Total", "Data", "Estado"])  # Cabeçalhos
            writer.writerows(vendas_data)

        # Ler os dados do CSV
        df = pd.read_csv(vendas_csv_path, sep=",", decimal=".")
        if not df.empty:
            df["Data"] = pd.to_datetime(df["Data"], errors="coerce")
            df = df.dropna(subset=["Data"]).sort_values("Data")

        plt.figure(figsize=(10, 6))
        if df.empty:
            plt.text(0.5, 0.5, "Nenhuma venda registrada", ha="center", va="center")
        else:
            plt.plot(df["Data"], df["Valor_Total"], color="#246C4D", linewidth=2)
        plt.xlabel('Data')
        plt.ylabel('Valor Total')
        plt.title('Evolução do Valor Total ao Longo do Tempo')
        plt.tight_layout()
        # Salve o gráfico em um arquivo
        grafico_path = IMG_DIR / "grafico.png"
        plt.savefig(grafico_path)
        plt.close()
        img = ft.Container(
            content=ft.Column(
                [
                    ft.Text("Vendas", size=25, color="#163E2D", weight=ft.FontWeight.BOLD),
                    ft.Text("Acompanhe a evolução das vendas registradas.", size=14, color="#64746B"),
                    ft.Image(src=grafico_path.read_bytes(), fit=ft.BoxFit.CONTAIN, width=900),
                ],
                spacing=12,
                scroll=ft.ScrollMode.AUTO,
            ),
            bgcolor="white",
            border_radius=14,
            border=ft.Border.all(1, "#DCE7DF"),
            padding=24,
            margin=20,
            expand=True,
        )
        return img
async def main(page: ft.Page):
    App(page)
    await page.window.center()
    page.window.maximized = True
    page.update()

if __name__ == "__main__":
    ft.run(main)