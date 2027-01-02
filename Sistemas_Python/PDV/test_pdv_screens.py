import json
import asyncio
import sqlite3
import tempfile
import unittest
from contextlib import closing
from datetime import datetime
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import AsyncMock, MagicMock, patch

import flet as ft
from flet.messaging.session import Session
import principal.pdv as pdv


class PdvScreensTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.base = Path(directory.name)
        self.database = self.base / "db.sqlite"
        user_path = self.base / "user.json"
        user_path.write_text(json.dumps({"id": 1, "grau": "Admin"}), encoding="utf-8")
        with closing(sqlite3.connect(self.database)) as conn:
            conn.executescript(
                """
                CREATE TABLE Estoque (id INTEGER PRIMARY KEY, Produto TEXT,
                    Valor_Unitario REAL, Quantidade INTEGER, Data TEXT, Validade TEXT);
                CREATE TABLE Vendas (id INTEGER PRIMARY KEY, User TEXT, Cliente TEXT,
                    Compras TEXT, Valor_Total REAL, Data TEXT, Estado TEXT);
                CREATE TABLE cadastros_Usuarios (id INTEGER PRIMARY KEY, nome TEXT,
                    Tel TEXT, email TEXT, sexo TEXT, grau TEXT, senha TEXT);
                INSERT INTO Estoque (Produto, Valor_Unitario, Quantidade)
                    VALUES ('Produto', 12.5, 5);
                """
            )
            conn.commit()
        for name, value in (
            ("TEMP_USER_PATH", user_path),
            ("DB_PATH", self.database),
            ("BASE_DIR", self.base),
            ("IMG_DIR", self.base),
        ):
            patcher = patch.object(pdv, name, value)
            patcher.start()
            self.addCleanup(patcher.stop)
        self.page = MagicMock()
        self.page.controls = []
        self.app = pdv.App(self.page)

    def get_sale_controls(self, view=None):
        view = view or self.app.create_pdv_page()
        if isinstance(view.content, ft.Row):
            view = view.content.controls[1]
        body = view.content.controls[1].content.controls[0]
        left, right = body.controls
        fields = left.content.controls[1].content.controls[0].controls
        grid = left.content.controls[2].content.controls[1].controls[0]
        summary = right.content.content.controls
        return fields, grid, [summary[4].content.controls[1], summary[5], summary[6]], summary[3]

    def add_product(self, fields):
        for control, value in zip(fields, ["1", "Produto", "2", "12,50"]):
            control.value = value
        fields[4].on_click(None)

    def test_screens_are_constructed_with_current_flet(self):
        for name in (
            "create_pdv_page",
            "create_cadastro_usuario_page",
            "create_cadastro_produto_page",
            "create_vendas_page",
        ):
            with self.subTest(screen=name):
                self.assertIsInstance(getattr(self.app, name)(), ft.Container)

    def test_navigation_and_payment_with_real_flet_session(self):
        session = Session(MagicMock())
        self.app = pdv.App(session.page)
        session.get_page_patch()
        self.app.show_pdv(None)
        fields, grid, actions, payment = self.get_sale_controls(self.app.current_page)
        self.add_product(fields)
        payment.value = "pix"
        actions[1].on_click(None)
        confirmation = session.page._dialogs.controls[-1]
        confirmation.actions[0].on_click(None)
        receipt = session.page._dialogs.controls[-1]
        receipt.actions[0].on_click(None)
        self.assertFalse(any(dialog.open for dialog in session.page._dialogs.controls))
        self.assertEqual(actions[0].value, "R$ 0,00")
        for name in ("show_cadastro_usuario", "show_cadastro_produto", "show_vendas", "show_home"):
            with self.subTest(screen=name):
                getattr(self.app, name)(None)

    def test_dashboard_refresh_search_and_quick_action(self):
        session = Session(MagicMock())
        self.app = pdv.App(session.page)
        session.get_page_patch()
        with closing(sqlite3.connect(self.database)) as conn:
            conn.execute(
                "INSERT INTO Vendas (User, Cliente, Compras, Valor_Total, Data, Estado, "
                "Horario, Forma_Pagamento, Quantidade_Itens) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
                ("1", "12345678900", "Produto", 25, datetime.now().date().isoformat(),
                 "Pago", "10:30:00", "Pix", 2),
            )
            conn.commit()
        self.app.show_home(None)
        main = self.app.background_image.content.controls[1].content.controls
        topbar = main[0].content
        content = main[1].content.controls
        self.assertTrue(topbar.wrap)
        metric = content[2].controls[0].content.content.controls[1]
        self.assertEqual(metric.value, "R$ 25,00")
        table = content[3].content.controls[2].controls[0]
        self.assertEqual(table.rows[0].cells[2].content.value, "12345678900")
        search = topbar.controls[1]
        search.value = "inexistente"
        search.on_submit(None)
        self.assertEqual(table.rows, [])
        self.assertTrue(content[3].content.controls[1].visible)
        search.value = "Produto"
        search.on_submit(None)
        self.assertEqual(len(table.rows), 1)
        content[1].controls[0].content.on_click(None)
        self.assertIsNotNone(self.app.current_page)
        self.app.show_home(None)
        self.assertIsNone(self.app.current_page)

    def test_dashboard_hides_admin_controls_for_other_roles(self):
        pdv.TEMP_USER_PATH.write_text(json.dumps({"id": 2, "grau": "Operador"}), encoding="utf-8")
        app = pdv.App(self.page)
        sidebar, panel = app.background_image.content.controls
        nav = sidebar.content.controls[2].controls
        self.assertEqual([item.content.controls[1].value for item in nav],
                         ["Início", "Dashboard", "PDV / Caixa", "Configurações"])
        topbar, body = panel.content.controls
        self.assertEqual(len(topbar.content.controls), 2)
        self.assertEqual(len(body.content.controls), 2)
        self.assertEqual(len(body.content.controls[1].controls), 1)

    def test_dashboard_tables_follow_available_width_and_keep_minimum(self):
        home_body = self.app.background_image.content.controls[1].content.controls[1].content.controls
        home_row = home_body[3].content.controls[2]
        self.app.show_dashboard(None)
        analytics_body = self.app.background_image.content.controls[1].content.controls[1].content.controls
        analytics_row = analytics_body[3].content.controls[3]
        for row in (home_row, analytics_row):
            with self.subTest(table=row):
                table = row.controls[0]
                row.on_size_change(SimpleNamespace(width=1500))
                self.assertEqual(table.width, 1500)
                row.on_size_change(SimpleNamespace(width=400))
                self.assertEqual(table.width, 700)
                row.on_size_change(SimpleNamespace(width=0))
                self.assertEqual(table.width, 700)
                self.assertEqual(row.scroll, ft.ScrollMode.AUTO)

    def test_cancel_restores_stock_and_closes_dialogs(self):
        session = Session(MagicMock())
        self.app = pdv.App(session.page)
        session.get_page_patch()
        self.app.show_pdv(None)
        fields, grid, actions, payment = self.get_sale_controls(self.app.current_page)
        self.add_product(fields)
        actions[2].on_click(None)
        session.page._dialogs.controls[-1].actions[0].on_click(None)
        session.page._dialogs.controls[-1].actions[0].on_click(None)
        self.assertFalse(any(dialog.open for dialog in session.page._dialogs.controls))
        self.assertEqual(actions[0].value, "R$ 0,00")
        with closing(sqlite3.connect(self.database)) as conn:
            self.assertEqual(conn.execute("SELECT Quantidade FROM Estoque").fetchone()[0], 5)
            self.assertEqual(conn.execute("SELECT Estado FROM Vendas").fetchone()[0], "Cancelado")

    def test_add_and_remove_product_updates_table_and_stock(self):
        fields, grid, actions, _ = self.get_sale_controls()
        self.add_product(fields)
        self.assertEqual(len(grid.rows), 1)
        self.assertEqual(actions[0].value, "R$ 25,00")
        grid.rows[0].cells[-1].content.controls[0].on_click(None)
        self.assertEqual(len(grid.rows), 0)
        self.assertEqual(actions[0].value, "R$ 0,00")
        with closing(sqlite3.connect(self.database)) as conn:
            self.assertEqual(conn.execute("SELECT Quantidade FROM Estoque").fetchone()[0], 5)

    def test_inactive_product_is_not_offered_or_added(self):
        fields, grid, _, _ = self.get_sale_controls()
        with closing(sqlite3.connect(self.database)) as conn:
            conn.execute("UPDATE Estoque SET Ativo=0")
            conn.commit()
        fields[0].value = "1"
        fields[0].on_submit(SimpleNamespace(control=fields[0]))
        self.assertEqual(fields[0].error, "Produto não encontrado")
        fields[1].value = "Produto"
        fields[1].on_submit(SimpleNamespace(control=fields[1]))
        self.assertEqual(fields[1].error, "Produto não encontrado")
        self.add_product(fields)
        self.assertEqual(grid.rows, [])
        with closing(sqlite3.connect(self.database)) as conn:
            self.assertEqual(conn.execute("SELECT Quantidade FROM Estoque").fetchone()[0], 5)

    def test_reserved_product_can_be_sold_after_deactivation_and_rename(self):
        fields, _, actions, payment = self.get_sale_controls()
        self.add_product(fields)
        with closing(sqlite3.connect(self.database)) as conn:
            conn.execute("UPDATE Estoque SET Ativo=0, Produto='Renomeado'")
            conn.commit()
        payment.value = "pix"
        actions[1].on_click(None)
        self.page.show_dialog.call_args.args[0].actions[0].on_click(None)
        self.page.show_dialog.call_args.args[0].actions[0].on_click(None)
        with closing(sqlite3.connect(self.database)) as conn:
            self.assertEqual(conn.execute("SELECT produto FROM Itens_Venda").fetchone()[0], "Produto")
            self.assertEqual(conn.execute("SELECT Quantidade FROM Estoque").fetchone()[0], 3)

    def test_reserved_inactive_product_can_be_removed(self):
        fields, grid, _, _ = self.get_sale_controls()
        self.add_product(fields)
        with closing(sqlite3.connect(self.database)) as conn:
            conn.execute("UPDATE Estoque SET Ativo=0")
            conn.commit()
        grid.rows[0].cells[-1].content.controls[0].on_click(None)
        with closing(sqlite3.connect(self.database)) as conn:
            self.assertEqual(conn.execute("SELECT Quantidade FROM Estoque").fetchone()[0], 5)

    def test_payment_receipt_accepts_decimal_comma_and_saves_sale(self):
        fields, _, actions, payment = self.get_sale_controls()
        self.add_product(fields)
        payment.value = "pix"
        actions[1].on_click(None)
        confirmation = self.page.show_dialog.call_args.args[0]
        confirmation.actions[0].on_click(None)
        receipt = self.page.show_dialog.call_args.args[0]
        self.assertEqual(receipt.title.value, "Prévia do comprovante (não fiscal)")
        receipt.actions[0].on_click(None)
        with closing(sqlite3.connect(self.database)) as conn:
            self.assertEqual(
                conn.execute("SELECT Valor_Total, Estado, Forma_Pagamento, Quantidade_Itens FROM Vendas").fetchone(),
                (25.0, "Pago", "Pix", 2),
            )
            self.assertRegex(conn.execute("SELECT Horario FROM Vendas").fetchone()[0], r"^\d{2}:\d{2}:\d{2}$")
            self.assertEqual(conn.execute(
                "SELECT produto, quantidade, valor_total FROM Itens_Venda"
            ).fetchone(), ("Produto", 2, "25"))

    def test_product_registration_requires_selected_date(self):
        screen = self.app.create_cadastro_produto_page()
        form = screen.content.controls[1].content.controls[0].controls[0].content.content.controls
        form[3].value = "Outro"
        form[5].controls[0].value = "10,00"
        form[5].controls[1].value = "3"
        form[9].on_click(None)
        with closing(sqlite3.connect(self.database)) as conn:
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM Estoque").fetchone()[0], 1)
        date_button = form[7].controls[0]
        date_button.on_click(None)
        picker = self.page.show_dialog.call_args.args[0]
        picker.value = datetime(2030, 1, 2)
        picker.on_change(SimpleNamespace(control=picker))
        form[4].value = "Mercearia"
        form[9].on_click(None)
        with closing(sqlite3.connect(self.database)) as conn:
            self.assertEqual(
                conn.execute("SELECT Validade FROM Estoque WHERE Produto='Outro'").fetchone()[0],
                "2030-01-02",
            )
            self.assertEqual(conn.execute("SELECT Categoria FROM Estoque WHERE Produto='Outro'").fetchone()[0],
                             "Mercearia")

    def test_dashboard_navigation_and_operator_restriction(self):
        session = Session(MagicMock())
        app = pdv.App(session.page)
        session.get_page_patch()
        home = app.background_image
        home.content.controls[0].content.controls[2].controls[1].on_click(None)
        self.assertIsNot(app.background_image, home)
        self.assertEqual(app.background_image.content.controls[1].content.controls[0]
                         .content.controls[0].controls[0].value, "Dashboard")
        session.get_page_patch()
        app.show_home(None)
        pdv.TEMP_USER_PATH.write_text(json.dumps({"id": 2, "grau": "Operador"}), encoding="utf-8")
        operator = pdv.App(MagicMock(controls=[]))
        home = operator.background_image
        operator.show_dashboard(None)
        self.assertIs(operator.background_image, home)

    def test_dashboard_month_filter_search_and_export(self):
        session = Session(MagicMock())
        app = pdv.App(session.page)
        with closing(sqlite3.connect(self.database)) as conn:
            conn.execute("UPDATE Estoque SET Categoria='Mercearia' WHERE Produto='Produto'")
            conn.execute("INSERT INTO Vendas (Valor_Total, Data, Estado) VALUES (10, '2025-01-15', 'Pago')")
            pdv.save_sale_items(conn, 1, [["1", "Produto", "1", "10"]], pdv.Decimal("10"))
            conn.commit()
        app.show_dashboard(None)
        top, body = app.background_image.content.controls[1].content.controls
        period, export, search = top.content.controls[1:4]
        period.value = "2025-01-01"
        period.on_select(None)
        summary = body.content.controls[1]
        self.assertEqual(summary.controls[0].content.content.controls[1].value, "R$ 10,00")
        table = body.content.controls[3].content.controls[3].controls[0]
        self.assertEqual(len(table.rows), 1)
        search.value = "nada"
        search.on_change(None)
        self.assertEqual(len(table.rows), 0)
        search.value = "mercearia"
        search.on_change(None)
        self.assertEqual(len(table.rows), 1)
        with patch.object(app.analytics_picker, "save_file", new_callable=AsyncMock) as save:
            asyncio.run(export.on_click(None))
            self.assertIn(b"Produto", save.call_args.kwargs["src_bytes"])
            self.assertEqual(save.call_args.kwargs["file_name"], "dashboard-2025-01.csv")

    def test_category_can_be_set_for_existing_product(self):
        with closing(sqlite3.connect(self.database)) as conn:
            conn.execute("UPDATE Estoque SET Validade='Data Selecionada: 2030-01-02'")
            conn.commit()
        screen = self.app.create_cadastro_produto_page()
        responsive = screen.content.controls[1].content.controls[0]
        form = responsive.controls[0].content.content.controls
        table = responsive.controls[1].content.content.controls[2].controls[0]
        table.rows[0].cells[-1].content.controls[0].on_click(None)
        form[4].value = "Mercearia"
        form[9].on_click(None)
        with closing(sqlite3.connect(self.database)) as conn:
            self.assertEqual(conn.execute("SELECT Categoria FROM Estoque").fetchone()[0], "Mercearia")
        self.assertIn("sucesso", form[8].value)

    def test_product_screen_import_deactivate_and_reactivate(self):
        session = Session(MagicMock())
        app = pdv.App(session.page)
        session.get_page_patch()
        app.show_cadastro_produto(None)
        session.get_page_patch()
        sidebar, screen = app.current_page.content.controls
        self.assertEqual(sidebar.content.controls[2].controls[3].bgcolor, "#2E7259")
        topbar = screen.content.controls[0].content
        responsive = screen.content.controls[1].content.controls[0]
        listing = responsive.controls[1].content.content.controls
        table = listing[2].controls[0]
        table.rows[0].cells[-1].content.controls[1].on_click(None)
        session.page._dialogs.controls[-1].actions[-1].on_click(None)
        self.assertEqual(table.rows, [])
        status = listing[1].controls[1]
        status.value = "inactive"
        status.on_select(None)
        self.assertEqual(len(table.rows), 1)
        table.rows[0].cells[-1].content.controls[1].on_click(None)
        session.page._dialogs.controls[-1].actions[-1].on_click(None)
        status.value = "active"
        status.on_select(None)
        csv_path = self.base / "produtos.csv"
        csv_path.write_text("produto;categoria;valor_unitario;quantidade;validade\n"
                            "Leite;Laticinios;4,20;2;2030-01-02\n", encoding="utf-8")
        with patch.object(app.analytics_picker, "pick_files", new_callable=AsyncMock) as picker:
            picker.return_value = [SimpleNamespace(path=str(csv_path))]
            asyncio.run(topbar.controls[2].on_click(None))
        self.assertEqual(len(table.rows), 2)
        session.get_page_patch()

    def test_product_management_is_admin_only(self):
        pdv.TEMP_USER_PATH.write_text(json.dumps({"id": 2, "grau": "Operador"}), encoding="utf-8")
        app = pdv.App(MagicMock(controls=[]))
        home = app.background_image
        app.show_cadastro_produto(None)
        self.assertIs(app.background_image, home)
        with self.assertRaises(PermissionError):
            app.create_cadastro_produto_page()

    def test_product_lookup_by_id_or_name_and_navigation_guard(self):
        self.page.add.side_effect = self.page.controls.append
        self.app.show_pdv(None)
        fields, grid, actions, _ = self.get_sale_controls(self.app.current_page)
        fields[0].value = "1"
        fields[0].on_submit(SimpleNamespace(control=fields[0]))
        self.assertEqual((fields[1].value, fields[3].value), ("Produto", "12,50"))
        fields[1].value = "prod"
        fields[1].on_submit(SimpleNamespace(control=fields[1]))
        self.assertEqual(fields[0].value, "1")
        fields[2].value = "2"
        fields[4].on_click(None)
        current = self.app.current_page
        self.assertTrue(self.page.window.prevent_close)
        self.app.on_window_event(SimpleNamespace(type=ft.WindowEventType.CLOSE))
        self.assertIn("Venda em andamento", self.page.show_dialog.call_args.args[0].title.value)
        self.app.show_home(None)
        self.assertIs(self.app.current_page, current)
        self.assertIn("Venda em andamento", self.page.show_dialog.call_args.args[0].title.value)
        grid.rows[0].cells[-1].content.controls[0].on_click(None)
        self.assertFalse(self.page.window.prevent_close)
        self.app.show_home(None)
        self.assertIsNone(self.app.current_page)

    def test_payment_methods_are_saved_and_dashboard_receives_product_id(self):
        for value, label in (("credito", "Cartão de Crédito"), ("debito", "Cartão de Débito")):
            with self.subTest(value=value):
                fields, _, actions, payment = self.get_sale_controls()
                self.add_product(fields)
                index = {"credito": 1, "debito": 2}[value]
                payment.content.controls[index].on_click(None)
                self.assertEqual(payment.value, value)
                actions[1].on_click(None)
                self.page.show_dialog.call_args.args[0].actions[1].on_click(None)
                with closing(sqlite3.connect(self.database)) as conn:
                    self.assertEqual(conn.execute(
                        "SELECT Forma_Pagamento FROM Vendas ORDER BY id DESC LIMIT 1").fetchone()[0], label)
                    self.assertEqual(conn.execute(
                        "SELECT produto_id FROM Itens_Venda ORDER BY id DESC LIMIT 1").fetchone()[0], 1)

    def test_product_code_must_match_name_and_does_not_change_stock(self):
        fields, grid, _, _ = self.get_sale_controls()
        for control, value in zip(fields, ["999", "Produto", "2", "12,50"]):
            control.value = value
        fields[4].on_click(None)
        self.assertEqual(len(grid.rows), 0)
        self.assertIn("produto válido", self.page.show_dialog.call_args.args[0].title.value)
        with closing(sqlite3.connect(self.database)) as conn:
            self.assertEqual(conn.execute("SELECT Quantidade FROM Estoque").fetchone()[0], 5)

    def test_cancellation_failure_keeps_cart_and_rolls_back(self):
        fields, grid, actions, _ = self.get_sale_controls()
        self.add_product(fields)
        with closing(sqlite3.connect(self.database)) as conn:
            conn.execute("DELETE FROM Estoque")
            conn.commit()
        actions[2].on_click(None)
        self.page.show_dialog.call_args.args[0].actions[0].on_click(None)
        self.page.show_dialog.call_args.args[0].actions[0].on_click(None)
        self.assertEqual(len(grid.rows), 1)
        self.assertIn("Não foi possível cancelar", self.page.show_dialog.call_args.args[0].title.value)
        with closing(sqlite3.connect(self.database)) as conn:
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM Vendas").fetchone()[0], 0)

    def test_cpf_discount_updates_summary_and_invalid_cpf_blocks_payment(self):
        view = self.app.create_pdv_page()
        fields, _, actions, _ = self.get_sale_controls(view)
        cpf = view.content.controls[1].content.controls[0].controls[0].content.controls[0].content.controls[4].content.controls[1]
        self.add_product(fields)
        with closing(sqlite3.connect(self.database)) as conn:
            conn.executemany("INSERT INTO Vendas (Cliente, Estado) VALUES (?, 'Pago')",
                             [("529.982.247-25",)] * 5)
            conn.commit()
        cpf.value = "529.982.247-25"
        cpf.on_blur(SimpleNamespace(control=cpf))
        self.assertEqual(actions[0].value, "R$ 23,75")
        cpf.value = "123"
        cpf.on_change(SimpleNamespace(control=cpf))
        self.assertEqual(actions[0].value, "R$ 25,00")
        actions[1].on_click(None)
        self.assertEqual(cpf.error, "CPF inválido")

    def test_item_save_error_rolls_back_sale_and_keeps_items(self):
        fields, grid, actions, payment = self.get_sale_controls()
        self.add_product(fields)
        payment.value = "pix"
        actions[1].on_click(None)
        confirmation = self.page.show_dialog.call_args.args[0]
        with patch.object(pdv, "save_sale_items", side_effect=sqlite3.OperationalError("erro")):
            confirmation.actions[1].on_click(None)
        with closing(sqlite3.connect(self.database)) as conn:
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM Vendas").fetchone()[0], 0)
        self.assertEqual(len(grid.rows), 1)
        self.assertIn("Não foi possível registrar", self.page.show_dialog.call_args.args[0].title.value)

    def test_sale_and_registration_layouts_adapt_to_window_size(self):
        home_body = self.app.background_image.content.controls[1].content.controls[1].content.controls
        quick_actions = home_body[1].controls
        self.assertTrue(all(action.col["sm"] == 6 and action.col["xl"] == 3 for action in quick_actions))
        sale = self.app.create_pdv_page()
        layout = sale.content.controls[1].content.controls[0]
        self.assertIsInstance(layout, ft.ResponsiveRow)
        fields = layout.controls[0].content.controls[1].content.controls[0]
        self.assertIsInstance(fields, ft.ResponsiveRow)
        self.assertEqual(sum(control.col["xl"] for control in fields.controls), 12)
        self.assertEqual([control.col["xs"] for control in fields.controls], [6, 6, 6, 6, 12])
        self.assertTrue(all(control.width is None for control in fields.controls))
        self.assertEqual(layout.controls[0].content.controls[2].content.controls[1].scroll, ft.ScrollMode.ALWAYS)
        screen = self.app.create_cadastro_usuario_page()
        self.assertEqual(screen.content.controls[1].content.scroll, ft.ScrollMode.AUTO)
        screen = self.app.create_cadastro_produto_page()
        self.assertEqual(screen.content.controls[1].content.scroll, ft.ScrollMode.AUTO)

    def test_sales_report_keeps_sidebar_and_navigates_home(self):
        session = Session(MagicMock())
        app = pdv.App(session.page)
        session.get_page_patch()
        app.show_vendas(None)
        sidebar, report = app.current_page.content.controls
        self.assertEqual(sidebar.content.controls[2].controls[5].bgcolor, "#2E7259")
        self.assertIsInstance(report.content.controls[2].src, bytes)
        session.get_page_patch()
        sidebar.content.controls[2].controls[0].on_click(None)
        self.assertIsNone(app.current_page)

    def test_user_screen_create_edit_search_and_deactivate(self):
        with closing(sqlite3.connect(self.database)) as conn:
            conn.execute("INSERT INTO cadastros_Usuarios (id, nome, email, grau, ativo) "
                         "VALUES (1, 'Admin', 'admin@example.com', 'Admin', 1)")
            conn.commit()
        session = Session(MagicMock())
        app = pdv.App(session.page)
        session.get_page_patch()
        app.show_cadastro_usuario(None)
        main = app.current_page.content.controls[1]
        responsive = main.content.controls[1].content.controls[0]
        form = responsive.controls[0].content.content.controls
        listing = responsive.controls[1].content.content.controls
        form[2].value = "Maria"
        form[3].value = "(11) 99999-9999"
        form[4].value = "maria@example.com"
        form[6].value = "Feminino"
        form[7].controls[0].value = "Funcionário"
        form[8].value = "senha"
        form[10].on_click(None)
        table = listing[2].controls[0]
        search = listing[1].controls[0]
        search.value = "maria"
        search.on_change(None)
        self.assertEqual(len(table.rows), 1)
        row = table.rows[0]
        row.cells[4].content.controls[0].on_click(None)
        form[2].value = "Maria Silva"
        form[10].on_click(None)
        search.value = "silva"
        search.on_change(None)
        self.assertEqual(table.rows[0].cells[0].content.value, "Maria Silva")
        table.rows[0].cells[4].content.controls[1].on_click(None)
        session.page._dialogs.controls[-1].actions[1].on_click(None)
        self.assertEqual(table.rows[0].cells[3].content.content.value, "Inativo")
        session.get_page_patch()

    def test_non_admin_cannot_open_users_page(self):
        pdv.TEMP_USER_PATH.write_text(json.dumps({"id": 2, "grau": "Funcionário"}), encoding="utf-8")
        app = pdv.App(MagicMock(controls=[]))
        app.show_cadastro_usuario(None)
        self.assertIsNone(app.current_page)
        with self.assertRaises(PermissionError):
            app.create_cadastro_usuario_page()

    def test_user_listing_paginates_and_filters_by_profile(self):
        with closing(sqlite3.connect(self.database)) as conn:
            conn.executemany("INSERT INTO cadastros_Usuarios (nome, email, grau, ativo) VALUES (?, ?, ?, 1)",
                             [(f"Pessoa {i}", f"p{i}@example.com", "Admin" if i == 0 else "Funcionário")
                              for i in range(9)])
            conn.commit()
        view = self.app.create_cadastro_usuario_page()
        responsive = view.content.controls[1].content.controls[0]
        listing = responsive.controls[1].content.content.controls
        table = listing[2].controls[0]
        self.assertEqual(len(table.rows), 7)
        listing[3].controls[1].controls[1].on_click(None)
        self.assertEqual(len(table.rows), 2)
        listing[1].controls[1].value = "Admin"
        listing[1].controls[1].on_select(None)
        self.assertEqual(len(table.rows), 1)
        self.assertEqual(table.rows[0].cells[0].content.value, "Pessoa 0")


if __name__ == "__main__":
    unittest.main()
