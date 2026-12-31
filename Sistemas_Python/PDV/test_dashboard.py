import sqlite3
import tempfile
import unittest
from contextlib import closing
from datetime import date
from decimal import Decimal
from pathlib import Path

from dashboard import (available_months, ensure_sale_columns, format_currency,
                       load_analytics, load_dashboard, save_sale_items)


class DashboardTest(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.db = Path(self.directory.name) / "pdv.db"
        with closing(sqlite3.connect(self.db)) as conn:
            conn.executescript(
                """
                CREATE TABLE Vendas (
                    id INTEGER PRIMARY KEY, User TEXT, Cliente TEXT, Compras TEXT,
                    Valor_Total REAL, Data TEXT, Estado TEXT
                );
                CREATE TABLE Estoque (id INTEGER PRIMARY KEY, Produto TEXT, Quantidade INTEGER);
                INSERT INTO Estoque VALUES (1, 'Produto A', 5), (2, 'Produto B', 6), (3, 'Produto C', 0);
                INSERT INTO Vendas VALUES (1, '1', '123', '["Café"]', 100.5, '2026-12-30', 'Pago');
                INSERT INTO Vendas VALUES (2, '1', '456', '["Arroz"]', 20.25, '2026-12-31', 'Pago');
                INSERT INTO Vendas VALUES (3, '1', '', '["Leite"]', 'Total: R$ 5,00', '2026-12-31', 'Cancelado');
                """
            )
            conn.commit()
        ensure_sale_columns(self.db)

    def test_migration_preserves_existing_sales_and_is_idempotent(self):
        ensure_sale_columns(self.db)
        with closing(sqlite3.connect(self.db)) as conn:
            columns = {row[1] for row in conn.execute("PRAGMA table_info(Vendas)")}
            row = conn.execute(
                "SELECT Valor_Total, Horario, Forma_Pagamento, Quantidade_Itens FROM Vendas WHERE id=1"
            ).fetchone()
        self.assertTrue({"Horario", "Forma_Pagamento", "Quantidade_Itens"} <= columns)
        self.assertEqual(row, (100.5, None, None, None))

    def test_dashboard_sums_only_paid_sales_and_counts_low_stock(self):
        data = load_dashboard(self.db, date(2026, 12, 31))
        self.assertEqual(data.sales_total, Decimal("20.25"))
        self.assertEqual(data.previous_total, Decimal("100.5"))
        self.assertEqual(data.sales_count, 1)
        self.assertEqual(data.low_stock_count, 2)
        self.assertEqual([sale.id for sale in data.recent_sales], [3, 2, 1])
        self.assertEqual(data.recent_sales[0].total, Decimal("5.00"))
        self.assertEqual(format_currency(data.sales_total), "R$ 20,25")
        self.assertIsNone(data.recent_sales[1].payment)

    def test_search_filters_by_customer_sale_number_or_product(self):
        for search, expected in (("456", [2]), ("Café", [1]), ("3", [3, 1]), ("inexistente", [])):
            with self.subTest(search=search):
                result = load_dashboard(self.db, date(2026, 12, 31), search)
                self.assertEqual([sale.id for sale in result.recent_sales], expected)
                self.assertEqual(result.sales_count, 1)

    def test_no_sales_has_zero_totals(self):
        result = load_dashboard(self.db, date(2027, 1, 5))
        self.assertEqual(result.sales_count, 0)
        self.assertEqual(result.sales_total, Decimal("0"))
        self.assertEqual(result.previous_total, Decimal("0"))

    def test_invalid_legacy_total_is_not_silently_counted_as_zero(self):
        with closing(sqlite3.connect(self.db)) as conn:
            conn.execute("UPDATE Vendas SET Valor_Total = ? WHERE id = 2", ("inválido",))
            conn.commit()
        with self.assertRaises(ValueError):
            load_dashboard(self.db, date(2026, 12, 31))

    def test_analytics_includes_paid_history_but_excludes_missing_item_details(self):
        with closing(sqlite3.connect(self.db)) as conn:
            conn.execute("UPDATE Estoque SET Categoria='Mercearia' WHERE id=1")
            save_sale_items(conn, 2, [["1", "Produto A", "2", "10.00"],
                                      ["2", "Produto B", "1", "10.00"]], Decimal("20.25"))
            conn.commit()
        data = load_analytics(self.db, date(2026, 12, 1), date(2026, 12, 31))
        self.assertEqual(data.month_total, Decimal("120.75"))
        self.assertEqual(data.today_total, Decimal("20.25"))
        self.assertEqual(data.today_count, 1)
        self.assertEqual(data.daily_totals[30], Decimal("20.25"))
        self.assertEqual(data.incomplete_sales, 1)
        self.assertEqual(data.products[0].quantity, 2)
        self.assertEqual(sum(p.revenue for p in data.products), Decimal("20.25"))
        self.assertEqual(data.categories["Mercearia"], Decimal("13.50"))
        self.assertEqual(data.categories["Sem categoria"], Decimal("6.75"))
        self.assertEqual(available_months(self.db, date(2027, 1, 1)),
                         [date(2027, 1, 1), date(2026, 12, 1)])

    def test_allocation_preserves_cents_and_sales_are_filtered_by_month(self):
        with closing(sqlite3.connect(self.db)) as conn:
            save_sale_items(conn, 2, [["1", "Produto A", "1", "1"],
                                      ["2", "Produto B", "1", "1"],
                                      ["3", "Produto C", "1", "1"]], Decimal("1.00"))
            conn.commit()
        december = load_analytics(self.db, date(2026, 12, 1), date(2027, 1, 1))
        january = load_analytics(self.db, date(2027, 1, 1), date(2027, 1, 1))
        self.assertEqual(sum(p.revenue for p in december.products), Decimal("1.00"))
        self.assertEqual(january.products, [])
        self.assertEqual(january.previous_month_total, Decimal("120.75"))


if __name__ == "__main__":
    unittest.main()
