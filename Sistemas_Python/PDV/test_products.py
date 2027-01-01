import sqlite3
import tempfile
import unittest
from contextlib import closing
from datetime import date
from pathlib import Path

from dashboard import ensure_sale_columns, load_analytics, load_dashboard
from products import import_products_csv, list_products, save_product, set_product_active


class ProductTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.db = Path(directory.name) / "test.db"
        with closing(sqlite3.connect(self.db)) as conn:
            conn.executescript("""
                CREATE TABLE Estoque (id INTEGER PRIMARY KEY, Produto TEXT, Valor_Unitario REAL,
                                      Quantidade INTEGER, Data TEXT, Validade TEXT);
                CREATE TABLE Vendas (id INTEGER PRIMARY KEY, User TEXT, Cliente TEXT, Compras TEXT,
                                     Valor_Total REAL, Data TEXT, Estado TEXT);
                INSERT INTO Estoque VALUES (1, 'Cafe', 10, 4, '01/01/2020',
                                            'Data Selecionada: 2030-01-02');
            """)
            conn.commit()
        ensure_sale_columns(self.db)
        ensure_sale_columns(self.db)

    def test_create_edit_filter_and_reactivate(self):
        save_product(self.db, None, "Açúcar", "Mercearia", "12,50", "2", "2030-01-02")
        product = list_products(self.db, search="açuc")[0]
        self.assertEqual((product.name, str(product.price), product.category), ("Acucar", "12.5", "Mercearia"))
        with self.assertRaisesRegex(ValueError, "cadastrado"):
            save_product(self.db, None, "ACUCAR", "", "2", "1", "2030-01-02")
        save_product(self.db, product.id, "Acucar", "Padaria", "13", "0", "2030-01-02", 2)
        self.assertEqual(len(list_products(self.db, category="Padaria")), 1)
        set_product_active(self.db, product.id, False)
        self.assertEqual(len(list_products(self.db)), 1)
        self.assertEqual(list_products(self.db, active=False)[0].id, product.id)
        set_product_active(self.db, product.id, True)
        self.assertEqual(len(list_products(self.db)), 2)
        self.assertEqual(list_products(self.db, search="Cafe")[0].expiry, "2030-01-02")

    def test_reject_invalid_and_stale_stock(self):
        for price, quantity, expiry in [("-1", "1", "2030-01-02"), ("1.001", "1", "2030-01-02"),
                                        ("1", "-1", "2030-01-02"), ("1", "1", ""),
                                        ("1e100", "1", "2030-01-02")]:
            with self.subTest(price=price, quantity=quantity, expiry=expiry):
                with self.assertRaises(ValueError):
                    save_product(self.db, None, "Novo", "", price, quantity, expiry)
        with self.assertRaisesRegex(ValueError, "alterado"):
            save_product(self.db, 1, "Cafe", "", "10", "9", "2030-01-02", 3)
        self.assertEqual(list_products(self.db)[0].quantity, 4)

    def test_csv_atomic_on_bad_or_duplicate_row(self):
        header = "produto;categoria;valor_unitario;quantidade;validade\n"
        first = "Leite;Laticinios;4,20;2;2030-01-02\n"
        for second in ("Cafe;;2;1;2030-01-02\n", "Banana;;2;-1;2030-01-02\n",
                       "Leite;;2;1;2030-01-02\n"):
            with self.subTest(row=second), self.assertRaises(ValueError):
                import_products_csv(self.db, (header + first + second).encode())
            self.assertEqual(len(list_products(self.db)), 1)
        self.assertEqual(import_products_csv(self.db, (header + first).encode()), 1)
        self.assertEqual(len(list_products(self.db)), 2)
        with self.assertRaisesRegex(ValueError, "UTF-8"):
            import_products_csv(self.db, b"\xff")
        with self.assertRaisesRegex(ValueError, "Cabeçalho"):
            import_products_csv(self.db, b"nome;valor\nx;2")
        with self.assertRaisesRegex(ValueError, "Cabeçalho"):
            import_products_csv(self.db, b'"unterminated')

    def test_dashboard_excludes_inactive_products(self):
        set_product_active(self.db, 1, False)
        today = date.today()
        self.assertEqual(load_analytics(self.db, today, today).product_count, 0)
        self.assertEqual(load_dashboard(self.db, today).low_stock_count, 0)


if __name__ == "__main__":
    unittest.main()
