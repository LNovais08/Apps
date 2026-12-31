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

    def get_sale_controls(self):
        view = self.app.create_pdv_page()
        layout = view.content.controls
        fields = layout[1].controls
        grid = layout[2].content.controls[0].controls[0]
        actions = layout[3].controls
        return fields, grid, actions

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
        layout = self.app.current_page.content.controls
        self.add_product(layout[1].controls)
        layout[3].controls[1].on_click(None)
        payment = session.page._dialogs.controls[-1]
        payment.content.controls[1].value = "pix"
        payment.actions[0].on_click(None)
        confirmation = session.page._dialogs.controls[-1]
        confirmation.actions[0].on_click(None)
        receipt = session.page._dialogs.controls[-1]
        receipt.actions[0].on_click(None)
        self.assertFalse(any(dialog.open for dialog in session.page._dialogs.controls))
        self.assertEqual(layout[3].controls[0].value, "Total: R$ 0,00")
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

    def test_cancel_restores_stock_and_closes_dialogs(self):
        session = Session(MagicMock())
        self.app = pdv.App(session.page)
        session.get_page_patch()
        self.app.show_pdv(None)
        layout = self.app.current_page.content.controls
        self.add_product(layout[1].controls)
        layout[3].controls[2].on_click(None)
        session.page._dialogs.controls[-1].actions[0].on_click(None)
        session.page._dialogs.controls[-1].actions[0].on_click(None)
        self.assertFalse(any(dialog.open for dialog in session.page._dialogs.controls))
        self.assertEqual(layout[3].controls[0].value, "Total: R$ 0,00")
        with closing(sqlite3.connect(self.database)) as conn:
            self.assertEqual(conn.execute("SELECT Quantidade FROM Estoque").fetchone()[0], 5)
            self.assertEqual(conn.execute("SELECT Estado FROM Vendas").fetchone()[0], "Cancelado")

    def test_add_and_remove_product_updates_table_and_stock(self):
        fields, grid, actions = self.get_sale_controls()
        self.add_product(fields)
        self.assertEqual(len(grid.rows), 1)
        self.assertEqual(actions[0].value, "Total: R$ 25,00")
        grid.rows[0].cells[-1].content.controls[0].on_click(None)
        self.assertEqual(len(grid.rows), 0)
        self.assertEqual(actions[0].value, "Total: R$ 0,00")
        with closing(sqlite3.connect(self.database)) as conn:
            self.assertEqual(conn.execute("SELECT Quantidade FROM Estoque").fetchone()[0], 5)

    def test_payment_receipt_accepts_decimal_comma_and_saves_sale(self):
        fields, _, actions = self.get_sale_controls()
        self.add_product(fields)
        actions[1].on_click(None)
        payment_dialog = self.page.show_dialog.call_args.args[0]
        payment_dialog.content.controls[1].value = "pix"
        payment_dialog.actions[0].on_click(None)
        confirmation = self.page.show_dialog.call_args.args[0]
        confirmation.actions[0].on_click(None)
        receipt = self.page.show_dialog.call_args.args[0]
        self.assertEqual(receipt.title.value, "Nota Fiscal")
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
        form = self.app.create_cadastro_produto_page().content.controls[0].content.controls
        form[1].value = "Outro"
        form[2].value = "10,00"
        form[3].value = "3"
        form[-1].on_click(None)
        form[-1].on_click(None)
        with closing(sqlite3.connect(self.database)) as conn:
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM Estoque").fetchone()[0], 1)
        date_button = form[4].controls[1]
        date_button.on_click(None)
        picker = self.page.show_dialog.call_args.args[0]
        picker.value = datetime(2030, 1, 2)
        picker.on_change(SimpleNamespace(control=picker))
        form[5].value = "Mercearia"
        form[-1].on_click(None)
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
        form = self.app.create_cadastro_produto_page().content.controls[0].content.controls
        form[1].value = "Produto"
        form[5].value = "Mercearia"
        form[-2].on_click(None)
        with closing(sqlite3.connect(self.database)) as conn:
            self.assertEqual(conn.execute("SELECT Categoria FROM Estoque").fetchone()[0], "Mercearia")
        self.assertIn("atualizada", form[6].value)

    def test_item_save_error_rolls_back_sale_and_keeps_items(self):
        fields, grid, actions = self.get_sale_controls()
        self.add_product(fields)
        actions[1].on_click(None)
        payment = self.page.show_dialog.call_args.args[0]
        payment.content.controls[1].value = "pix"
        payment.actions[0].on_click(None)
        confirmation = self.page.show_dialog.call_args.args[0]
        with patch.object(pdv, "save_sale_items", side_effect=sqlite3.OperationalError("erro")):
            confirmation.actions[1].on_click(None)
        with closing(sqlite3.connect(self.database)) as conn:
            self.assertEqual(conn.execute("SELECT COUNT(*) FROM Vendas").fetchone()[0], 0)
        self.assertEqual(len(grid.rows), 1)
        self.assertIn("Não foi possível registrar", self.page.show_dialog.call_args.args[0].title.value)

    def test_sale_and_registration_layouts_adapt_to_window_size(self):
        sale = self.app.create_pdv_page()
        layout = sale.content.controls
        self.assertTrue(layout[0].content.wrap)
        self.assertTrue(layout[1].wrap)
        self.assertEqual(layout[2].content.scroll, ft.ScrollMode.AUTO)
        self.assertTrue(layout[3].wrap)
        for screen in (self.app.create_cadastro_usuario_page(), self.app.create_cadastro_produto_page()):
            self.assertEqual(screen.content.scroll, ft.ScrollMode.AUTO)


if __name__ == "__main__":
    unittest.main()
