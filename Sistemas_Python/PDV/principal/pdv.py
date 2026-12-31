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
        self.page.window.min_width = 760
        self.page.window.min_height = 650
        self.page.bgcolor = "#F3F7F4"
        self.background_image = None
        self.current_page = None  # Armazenará a página atualmente visível

        # Ler as informações do usuário do arquivo temporário
        if not TEMP_USER_PATH.exists():
            raise FileNotFoundError(f"Informacoes temporarias nao encontradas: {TEMP_USER_PATH}")
        with open(TEMP_USER_PATH, "r", encoding="utf-8") as temp_file:
            user_info = json.load(temp_file)
        self.user_info = user_info
        self.is_admin = user_info["grau"] == "Admin"
        ensure_sale_columns(DB_PATH)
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
    def show_pdv(self, e):
        self.hide_background_image()
        if self.current_page:
            self.page.controls.remove(self.current_page)  # Remove a página atual
            self.current_page.visible = False  # Esconde a página atual, se existir
        self.current_page = self.create_pdv_page()
        self.page.add(self.current_page)
        self.page.update()

    async def closepdv(self, e):
        script_path = BASE_DIR / "login.py"
        subprocess.Popen([sys.executable, str(script_path)], cwd=BASE_DIR)
        await self.page.window.close()
    
    def show_cadastro_usuario(self, e):
        self.hide_background_image()
        if self.current_page:
            self.page.controls.remove(self.current_page)  # Remove a página atual
            self.current_page.visible = False
        self.current_page = self.create_cadastro_usuario_page()
        self.page.add(self.current_page)
        self.page.update()

    def show_cadastro_produto(self, e):
        self.hide_background_image()
        if self.current_page:
            self.page.controls.remove(self.current_page)  # Remove a página atual
            self.current_page.visible = False
        self.current_page = self.create_cadastro_produto_page()
        self.page.add(self.current_page)
        self.page.update()

    def show_vendas(self, e):
        self.hide_background_image()
        if self.current_page:
            self.page.controls.remove(self.current_page)  # Remove a página atual
            self.current_page.visible = False
        self.current_page = self.create_vendas_page()
        self.page.add(self.current_page)
        self.page.update()

    def show_home(self, e):
        self.show_landing(False)

    def show_dashboard(self, e):
        if self.is_admin:
            self.show_landing(True)

    def show_landing(self, analytics):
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

    def create_home_page(self, analytics=False):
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
            nav_item("Início", ft.Icons.HOME_OUTLINED, self.show_home, selected=not analytics),
            nav_item("Dashboard", ft.Icons.DASHBOARD_OUTLINED, self.show_dashboard,
                     selected=analytics, disabled=not self.is_admin),
            nav_item("PDV / Caixa", ft.Icons.SHOPPING_CART_OUTLINED, self.show_pdv),
        ]
        if self.is_admin:
            nav.extend([
                nav_item("Produtos", ft.Icons.INVENTORY_2_OUTLINED, self.show_cadastro_produto),
                nav_item("Usuários", ft.Icons.PEOPLE_OUTLINED, self.show_cadastro_usuario),
                nav_item("Relatórios", ft.Icons.BAR_CHART, self.show_vendas),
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

        if analytics:
            return self.create_analytics_page(sidebar)

        def quick_action(title, subtitle, icon, action, primary=False):
            return ft.Container(
                col={"xs": 12, "sm": 6, "lg": 3},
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
                    border_radius=9, padding=16, height=76, on_click=action,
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
                            border_radius=9, padding=18, height=125,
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
                                ft.Row([sales_table], scroll=ft.ScrollMode.AUTO),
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
    def create_pdv_page(self):
        # Exemplo de criação da página PDV
        items = []

        def update_total():
            total = calculate_total(items, desconto_value.value)
            total_text.value = f"Total: R$ {total:.2f}".replace(".", ",")
            self.page.update()

        def adjust_stock(produto, quantidade_delta):
            with closing(sqlite3.connect(DB_PATH)) as conn:
                with conn:
                    cursor = conn.cursor()
                    cursor.execute(
                        "SELECT Quantidade FROM Estoque WHERE Produto = ?",
                        (produto,),
                    )
                    result = cursor.fetchone()
                    if result is None:
                        raise ValueError("Produto nao encontrado no estoque")
                    nova_quantidade = int(result[0]) + int(quantidade_delta)
                    if nova_quantidade < 0:
                        raise ValueError("Estoque insuficiente")
                    cursor.execute(
                        "UPDATE Estoque SET Quantidade = ? WHERE Produto = ?",
                        (nova_quantidade, produto),
                    )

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

                produto = unidecode.unidecode(Produto.value).strip()
                try:
                    adjust_stock(produto, -qtd)
                except ValueError as exc:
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
                txt_number.value = ""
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
                produto = unidecode.unidecode(item[1]).strip()
                adjust_stock(produto, int(item[2]))
                items.pop(index)
                update_table()
                update_total()

            return delete_click
        
        def edit_item(index):
            def edit_click(e):
                item = items[index]
                produto = unidecode.unidecode(item[1]).strip()
                adjust_stock(produto, int(item[2]))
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
                        ft.DataCell(ft.Text(cell, color=ft.Colors.BLACK)) for cell in row
                    ] + [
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
            selected_payment = ft.RadioGroup(
                content=ft.Column([
                    ft.Radio(value="cartao", label="Cartão"),
                    ft.Radio(value="dinheiro", label="Dinheiro"),
                    ft.Radio(value="pix", label="Pix"),
                ], width=300)  # Define a largura do grupo de rádio
            )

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
                        ft.TextButton("Emitir Nota Fiscal", on_click=lambda e: gerar_nota_fiscal(second_modal)),
                        ft.TextButton("OK", on_click=lambda e: close_second_modal(second_modal)),
                    ],
                    actions_alignment=ft.MainAxisAlignment.END
                )
                self.page.pop_dialog()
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
                Estado1 = "Pago"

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
                    title=ft.Text("Nota Fiscal"),
                    content=nota_fiscal,
                    actions=[
                        ft.TextButton("OK", on_click=lambda e: close_second_modal(nota_fiscal_modal)),
                    ],
                    actions_alignment=ft.MainAxisAlignment.END
                )
                self.page.pop_dialog()
                self.page.show_dialog(nota_fiscal_modal)

            
            def close_second_modal(modal):
                payment_names = {"pix": "Pix", "dinheiro": "Dinheiro", "cartao": "Cartão"}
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
                txt_number.value = ""
                txt_valor.value = ""
                total_text.value = "Total: R$ 0,00"
                desconto_value.value = "00.00%"
                items.clear()
                update_table()
                n_nota_label.value = ids()
                cpf_value.value = ""
                self.page.update()

            modal = ft.AlertDialog(
                modal=True,
                title=ft.Text("Escolha o modo de Pagamento!"),
                content=ft.Column(
                    controls=[
                        ft.Text("Forma de Pagamento -> Cartão, Dinheiro ou Pix"),
                        selected_payment
                    ],
                    width=300, 
                    height=150  
                ),
                actions=[
                    ft.TextButton("OK", on_click=on_ok_click),
                ],
                actions_alignment=ft.MainAxisAlignment.END
            )
            self.page.show_dialog(modal)

        
        def cancelar(e):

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
                self.page.pop_dialog()
                for item in items:
                    produto = unidecode.unidecode(item[1]).strip()
                    adjust_stock(produto, int(item[2]))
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
                conn = sqlite3.connect(DB_PATH)
                cursor = conn.cursor()
                cursor.execute(
                    "INSERT INTO Vendas (User, Cliente, Compras, Valor_Total, Data, Estado, "
                    "Horario, Quantidade_Itens) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                    (User1, Cliente1, Compras1, Valor1, Data1, Estado1,
                     now.strftime("%H:%M:%S"), sum(int(item[2]) for item in items)),
                )
                conn.commit()
                conn.close()
                Codigo.value = ""
                Produto.value = ""
                txt_number.value = ""
                txt_valor.value = ""
                total_text.value = "Total: R$ 0,00"
                desconto_value.value = "00.00%"
                items.clear()
                update_table()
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
        Codigo = ft.TextField(label="Código", width=110, color="#1F3029", text_size=15, border_radius=8)
        Produto = ft.TextField(label="Produto", width=230, color="#1F3029", text_size=15, border_radius=8)
        txt_number = ft.TextField(label="Qtd", text_align=ft.TextAlign.CENTER, width=90, color="#1F3029", border_radius=8)
        txt_valor = ft.TextField(label="Valor unitário", text_align=ft.TextAlign.CENTER, width=140, color="#1F3029", border_radius=8)

        adicionar = ft.FilledButton(
            content="Adicionar",
            icon=ft.Icons.ADD,
            width=135,
            height=55,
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
        n_nota = ft.Text(value="Nº DA NOTA", size=11, weight=ft.FontWeight.BOLD, color="#64746B")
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
            self.page.update()

        def validate_cpf(e):
            if not validate_cpf_value(e.control.value):
                cpf_value.value = "CPF Inválido!!!"
                self.page.update()
                return False
            return True

        def buscador(e):
            conn = sqlite3.connect(DB_PATH)
            cursor = conn.cursor()
            cursor.execute("SELECT COUNT(*) FROM Vendas WHERE Cliente = ?", (cpf_value.value,))
            result = cursor.fetchone()[0]
            if result >= 10:
                desconto_value.value = "10%"
            elif result >= 5:
                desconto_value.value = "5%"
            else:
                desconto_value.value = "00.00%"
            desconto_value.update()
            conn.close()
        
        def on_blur_cpf(e):
            buscador(e)
            validate_cpf(e)
            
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
                [div1, div2, div3, div4, div5, div6, div7],
                spacing=24,
                run_spacing=12,
                wrap=True,
                alignment=ft.MainAxisAlignment.START,
                vertical_alignment=ft.CrossAxisAlignment.CENTER,
            ),
            alignment=ft.Alignment.CENTER,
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
            ft.DataColumn(label=ft.Text("", color=ft.Colors.BLACK))
        ]

        # Criando o DataGrid com as colunas definidas
        data_grid = ft.DataTable(
            columns=columns,
            rows=[],
            width=900,
            border=ft.Border.all(1, "#DCE7DF"),
            border_radius=10,
            heading_row_color="#EAF3EC",
            column_spacing=28,
            show_bottom_border=True,
        )

        cv = ft.Column([data_grid], scroll=ft.ScrollMode.AUTO)
        rv = ft.Row([cv], scroll=ft.ScrollMode.AUTO, expand=1, vertical_alignment=ft.CrossAxisAlignment.START)

        linha1 = ft.Row(
            controls=[Codigo, Produto, txt_number, txt_valor, adicionar],
            alignment=ft.MainAxisAlignment.START,
            vertical_alignment=ft.CrossAxisAlignment.CENTER,
            spacing=12,
            run_spacing=12,
            wrap=True,
        )
        linha2 = ft.Container(
            content=rv,
            alignment=ft.Alignment.TOP_CENTER,
            expand=True
        )

        # Contêiner adicional para contador e botões
        total_text = ft.Text("Total: R$ 0,00", size=22, weight=ft.FontWeight.BOLD, color="#163E2D")
        pagar_button = ft.FilledButton(
            content="Pagar",
            width=120,
            height=46,
            color="white",
            bgcolor="#246C4D",
            style=ft.ButtonStyle(
                shape=ft.RoundedRectangleBorder(radius=5)
            ),
            on_click=pagar
        )
        cancelar_button = ft.FilledButton(
            content="Cancelar",
            width=120,
            height=46,
            color="#984B43",
            bgcolor="#FBEDEA",
            style=ft.ButtonStyle(
                shape=ft.RoundedRectangleBorder(radius=5)
            ),
            on_click=cancelar
        )
        linha3 = ft.Row(
            controls=[total_text, pagar_button, cancelar_button],
            alignment=ft.MainAxisAlignment.END,
            vertical_alignment=ft.CrossAxisAlignment.CENTER,
            spacing=12,
            run_spacing=10,
            wrap=True,
        )

        principal = ft.Container(
            content=ft.Column(
                controls=[nave, linha1, linha2, linha3],
                spacing=16,
                expand=True,
            ),
            bgcolor="#F3F7F4",
            padding=20,
            expand=True
        )
        return principal

    #CRIANDO CADASTRO DE USUARIOS
    def create_cadastro_usuario_page(self):

        def link_clicked(e):
            nome1 = nome.value
            tel1 = tel.value
            email1 = email.value
            sexo1 = sexo.value
            senha1 = senha.value
            adm1 = adm.value
            email.error = senha.error = nome.error = tel.error = None
            sexo_erro.value = ""
            if not email1:
                email.error = "Preencha seu E-mail"
                self.page.update()
            elif not senha1:
                senha.error = "Preencha sua Senha"
                self.page.update()
            elif not nome1:
                nome.error = "Preencha seu Nome"
                self.page.update()
            elif not sexo1:
                sexo_erro.value = "Preencha qual o seu Sexo"
                self.page.update()
            elif not tel1:
                tel.error = "Preencha seu Telefone"
                self.page.update()
            else:
                # Conecta ao banco de dados e insere os valores
                conn = sqlite3.connect(DB_PATH)
                cursor = conn.cursor()
                cursor.execute("INSERT INTO cadastros_Usuarios (nome, Tel, email, sexo, grau, senha) VALUES (?, ?, ?, ?, ?, ?)", (nome1, tel1, email1, sexo1, adm1, senha1))
                conn.commit()
                conn.close()
                nome.value = ""
                tel.value = ""
                email.value = ""
                sexo.value = ""
                adm.value = ""
                senha.value = ""
                self.page.update()
        
        # Função para formatar e validar o telefone
        def format_telefone(e):
            raw_tel = ''.join(filter(str.isdigit, tel.value))[:11]  # Somente dígitos e max 11 caracteres
            formatted_tel = raw_tel
            if len(raw_tel) > 10:
                formatted_tel = f"({raw_tel[:2]}) {raw_tel[2:7]}-{raw_tel[7:11]}"
            elif len(raw_tel) > 6:
                formatted_tel = f"({raw_tel[:2]}) {raw_tel[2:6]}-{raw_tel[6:]}"
            elif len(raw_tel) > 2:
                formatted_tel = f"({raw_tel[:2]}) {raw_tel[2:]}"
            tel.value = formatted_tel
            self.page.update()

        # Itens para Cadastro de Usuário
        nome = ft.TextField(
            label="Nome",
            width=450,
            color="black",
            text_size=18,
            border_color="black",
            border_radius=5,
            label_style=ft.TextStyle(color="black"),
            prefix_icon=ft.Icons.PERSON
        )

        tel = ft.TextField(
            label="Telefone",
            width=450,
            color="black",
            text_size=18,
            border_color="black",
            border_radius=5,
            label_style=ft.TextStyle(color="black"),
            on_change=format_telefone,
            prefix_icon=ft.Icons.PHONE
        )

        email = ft.TextField(
            label="E-mail",
            width=450,
            color="black",
            border_color="black",
            border_radius=5,
            label_style=ft.TextStyle(color="black"),
            prefix_icon=ft.Icons.EMAIL
        )

        sexo = ft.RadioGroup(
            content=ft.Row(
                controls=[
                    ft.Radio(value="Feminino", label="Feminino", label_style=ft.TextStyle(color="black"), width=150),
                    ft.Radio(value="Masculino", label="Masculino", label_style=ft.TextStyle(color="black"), width=150),
                ],
                alignment=ft.MainAxisAlignment.START,
                wrap=True,
            ),
        )

        sexo_erro = ft.Text("", color="red")
        adm = ft.Dropdown(
            label="Perfil de acesso",
            width=450,
            options=[
                ft.DropdownOption("Admin"),
                ft.DropdownOption("Funcionário"),
            ],
            border_radius=5,
            border_color="black",
        )

        senha = ft.TextField(
            label="Senha",
            width=450,
            color="black",
            password=True,
            can_reveal_password=True,
            text_size=18,
            border_color="black",
            border_radius=5,
            label_style=ft.TextStyle(color="black"),
            prefix_icon=ft.Icons.KEY
        )

        # Botão de Cadastro
        cadastrar_button = ft.FilledButton(
            content="Cadastrar",
            on_click=link_clicked,
            style=ft.ButtonStyle(
                shape=ft.RoundedRectangleBorder(radius=10),
                color="white",
                bgcolor="#246C4D"
            ),
            width=450,
            height=50
        )
        cabecalho = ft.Column(
            [
                ft.Text("Cadastro de usuário", size=25, color="#163E2D", weight=ft.FontWeight.BOLD),
                ft.Text("Preencha os dados para criar um acesso.", size=14, color="#64746B"),
            ],
            spacing=6,
        )
        # Layout do formulário
        cadastrou = ft.Column(
            controls=[cabecalho, nome, tel, email, sexo, sexo_erro, adm, senha, cadastrar_button],
            horizontal_alignment=ft.CrossAxisAlignment.STRETCH,
            spacing=14,
            tight=True,
        )
        main = ft.Container(
            content=ft.Column(
                [ft.Container(content=cadastrou, width=520, padding=28, bgcolor="white", border_radius=14, border=ft.Border.all(1, "#DCE7DF"))],
                horizontal_alignment=ft.CrossAxisAlignment.CENTER,
                scroll=ft.ScrollMode.AUTO,
                expand=True,
            ),
            padding=20,
            alignment=ft.Alignment.TOP_CENTER,
            expand=True,
        )

        
        return main
    
    #CRIANDO CADASTRO DE PRODUTOS
    def create_cadastro_produto_page(self):
        data_validade = None

        def update_category(e):
            name = unidecode.unidecode(produto.value or "").strip()
            value = (categoria.value or "").strip()
            if not name or not value:
                category_feedback.value = "Informe o produto e a categoria para atualizar."
                category_feedback.color = "#AF3933"
            else:
                try:
                    with closing(sqlite3.connect(DB_PATH)) as conn:
                        with conn:
                            matches = conn.execute("SELECT id FROM Estoque WHERE Produto = ?", (name,)).fetchall()
                            if len(matches) != 1:
                                raise ValueError("Produto não encontrado ou com nome duplicado.")
                            conn.execute("UPDATE Estoque SET Categoria = ? WHERE id = ?", (value, matches[0][0]))
                    category_feedback.value = "Categoria atualizada para as próximas vendas."
                    category_feedback.color = "#24684F"
                except (sqlite3.Error, ValueError) as exc:
                    category_feedback.value = str(exc)
                    category_feedback.color = "#AF3933"
            self.page.update()

        def link_clicked(e):
            nonlocal data_validade
            # Obtém a data e hora atuais
            now = datetime.datetime.now()
            # Formata a data e hora como string
            data = now.strftime("%d/%m/%Y")
            produto.error = valor_unit.error = qtd.error = None
            produto1 = unidecode.unidecode(produto.value).strip()
            Validade1 = data_validade
            try:
                valor_unit1 = float(parse_money(valor_unit.value))
            except ValueError:
                valor_unit1 = None
            try:
                qtd1 = int(qtd.value)
            except (TypeError, ValueError):
                qtd1 = None
            if not produto1:
                produto.error = "Preencha o Nome do Produto"
                self.page.update()
            elif valor_unit1 is None:
                valor_unit.error = "Preencha o Valor Unitário"
                self.page.update()
            elif not Validade1:
                Validade.value = "Preencha a Data de Validade"
                Validade.color = "red"
                self.page.update()
            elif qtd1 is None or qtd1 <= 0:
                qtd.error = "Preencha a Quantidade"
                self.page.update()
            else:
                # Conecta ao banco de dados e insere os valores
                conn = sqlite3.connect(DB_PATH)
                cursor = conn.cursor()
                cursor.execute("INSERT INTO Estoque (Produto, Valor_Unitario, Quantidade, Data, Validade, Categoria) VALUES (?, ?, ?, ?, ?, ?)", (produto1, valor_unit1, qtd1, data, Validade1, (categoria.value or "").strip() or None))
                conn.commit()
                conn.close()
                produto.value = ""
                valor_unit.value = ""
                qtd.value = ""
                categoria.value = ""
                data_validade = None
                Validade.value = "Nenhuma DATA selecionada"
                Validade.color = "black"
                self.page.update()
        

        # Itens para Cadastro de Usuário
        produto = ft.TextField(
            label="Produto",
            width=450,
            color="black",
            text_size=18,
            border_color="black",
            border_radius=5,
            prefix_icon=ft.Icons.SHOPPING_BAG
        )

        valor_unit = ft.TextField(
            label="Valor Unitário",
            width=450,
            color="black",
            border_color="black",
            border_radius=5,
            prefix_icon=ft.Icons.MONEY
        )

        qtd = ft.TextField(
            label="Quantidade",
            width=450,
            color="black",
            text_size=18,
            border_color="black",
            border_radius=5,
            prefix_icon=ft.Icons.NUMBERS
        )
        categoria = ft.TextField(label="Categoria (opcional)", width=450, color="black",
                                 prefix_icon=ft.Icons.CATEGORY_OUTLINED)
        category_feedback = ft.Text("", size=12)
        update_category_button = ft.OutlinedButton("Atualizar categoria do produto existente",
                                                    on_click=update_category)

        def handle_date_change(e: ft.Event[ft.DatePicker]):
            nonlocal data_validade
            if e.control.value is None:
                return
            Validade.value = e.control.value.strftime('%Y-%m-%d')
            data_validade = Validade.value
            Validade.color = "black"
            self.page.update()

        def handle_dismissal(e):
            if data_validade is None:
                Validade.value = "Nenhuma DATA selecionada"

        # Botão para abrir o DatePicker
        ValidadeD = ft.FilledButton(
            "Data",
            icon=ft.Icons.CALENDAR_MONTH,
            bgcolor="#E7F2EA",
            color="#246C4D",
            on_click=lambda e: self.page.show_dialog(
                ft.DatePicker(
                    on_change=handle_date_change,
                    on_dismiss=handle_dismissal,
                )
            ),
        )
        
        # Label para exibir a data selecionada
        Validade = ft.Text("Nenhuma DATA selecionada", color="Black")

        # Linha com a data e o botão
        linha = ft.Row(
            controls=[Validade, ValidadeD],
            alignment=ft.MainAxisAlignment.SPACE_BETWEEN,
            vertical_alignment=ft.CrossAxisAlignment.CENTER,
            wrap=True,
            spacing=12,
            run_spacing=8,
        )

        # Botão de Cadastro
        cadastrar_button = ft.FilledButton(
            content="Cadastrar",
            on_click=link_clicked,
            style=ft.ButtonStyle(
                shape=ft.RoundedRectangleBorder(radius=10),
                color="white",
                bgcolor="#246C4D"
            ),
            width=450,
            height=50,
        )
        cabecalho = ft.Column(
            [
                ft.Text("Cadastro de produto", size=25, color="#163E2D", weight=ft.FontWeight.BOLD),
                ft.Text("Adicione produtos ao estoque.", size=14, color="#64746B"),
            ],
            spacing=6,
        )
        # Layout do formulário
        cadastrou = ft.Column(
            controls=[cabecalho, produto, valor_unit, qtd, linha, categoria, category_feedback,
                      update_category_button, cadastrar_button],
            horizontal_alignment=ft.CrossAxisAlignment.STRETCH,
            spacing=16,
            tight=True,
        )

        main = ft.Container(
            content=ft.Column(
                [ft.Container(content=cadastrou, width=520, padding=28, bgcolor="white", border_radius=14, border=ft.Border.all(1, "#DCE7DF"))],
                horizontal_alignment=ft.CrossAxisAlignment.CENTER,
                scroll=ft.ScrollMode.AUTO,
                expand=True,
            ),
            padding=20,
            alignment=ft.Alignment.TOP_CENTER,
            expand=True,
        )

        return main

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
                    ft.Image(src=str(grafico_path), fit=ft.BoxFit.CONTAIN, width=900),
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
    app = App(page)
    await page.window.center()

if __name__ == "__main__":
    ft.run(main)