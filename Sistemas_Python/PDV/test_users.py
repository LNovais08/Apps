import sqlite3
import tempfile
import unittest
from contextlib import closing
from pathlib import Path

from users import ensure_user_status, list_users, save_user, set_active


class UserManagementTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.db = Path(directory.name) / "users.db"
        with closing(sqlite3.connect(self.db)) as conn:
            conn.execute("CREATE TABLE cadastros_Usuarios (id INTEGER PRIMARY KEY, nome TEXT, Tel TEXT, "
                         "email TEXT, sexo TEXT, grau TEXT, senha TEXT)")
            conn.execute("INSERT INTO cadastros_Usuarios VALUES (1, 'Admin', '11999999999', "
                         "'admin@example.com', 'Feminino', 'Admin', 'antiga')")
            conn.commit()
        ensure_user_status(self.db)

    def test_migration_is_idempotent_and_preserves_existing_account(self):
        ensure_user_status(self.db)
        with closing(sqlite3.connect(self.db)) as conn:
            self.assertEqual(conn.execute("SELECT senha, ativo FROM cadastros_Usuarios").fetchone(), ("antiga", 1))

    def test_create_edit_filter_and_deactivate(self):
        save_user(self.db, 1, None, " Ana ", "(11) 99999-9999", "ana@example.com", "Feminino", "Funcionário", "123")
        user = list_users(self.db, "ANA", "Funcionário")[0]
        save_user(self.db, 1, user.id, "Ana Silva", user.phone, user.email, user.gender, user.role, "")
        set_active(self.db, 1, user.id, False)
        self.assertFalse(list_users(self.db, "silva")[0].active)
        with closing(sqlite3.connect(self.db)) as conn:
            self.assertEqual(conn.execute("SELECT senha FROM cadastros_Usuarios WHERE id=?", (user.id,)).fetchone()[0], "123")
        set_active(self.db, 1, user.id, True)
        self.assertTrue(list_users(self.db, "silva")[0].active)

    def test_validation_duplicate_and_admin_protection(self):
        with self.assertRaises(ValueError):
            save_user(self.db, 1, None, "Outra", "11999999999", "ADMIN@example.com", "Feminino", "Admin", "123")
        with self.assertRaises(ValueError):
            save_user(self.db, 1, None, "Outra", "11999999999", "erro", "Feminino", "Admin", "123")
        with self.assertRaises(ValueError):
            set_active(self.db, 1, 1, False)
        with self.assertRaises(ValueError):
            set_active(self.db, 2, 1, False)
        with self.assertRaises(ValueError):
            save_user(self.db, 1, 1, "Admin", "11999999999", "admin@example.com", "Feminino", "Funcionário", "")


if __name__ == "__main__":
    unittest.main()
