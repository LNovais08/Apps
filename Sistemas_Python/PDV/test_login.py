import json
import sqlite3
import sys
import tempfile
import unittest
from contextlib import closing
from pathlib import Path
from unittest.mock import AsyncMock, MagicMock, patch

import login
import principal.pdv as pdv
from principal.pdv import App


class LoginTest(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.base = Path(self.directory.name)
        self.db = self.base / "users.db"
        self.preferences = self.base / "preferences.json"
        preferences_patch = patch.object(login, "PREFERENCES_PATH", self.preferences)
        preferences_patch.start()
        self.addCleanup(preferences_patch.stop)
        with closing(sqlite3.connect(self.db)) as conn:
            with conn:
                conn.execute(
                    "CREATE TABLE cadastros_Usuarios "
                    "(id INTEGER, nome TEXT, Tel TEXT, email TEXT, sexo TEXT, grau TEXT, senha TEXT)"
                )
                conn.execute(
                    "INSERT INTO cadastros_Usuarios VALUES (?, ?, ?, ?, ?, ?, ?)",
                    (1, "Teste", "", "teste@example.com", "", "Admin", "senha"),
                )
        self.page = MagicMock()
        self.page.width = 1100
        self.page.window.center = AsyncMock()
        self.page.window.close = AsyncMock()
        await login.main(self.page)
        container = self.page.add.call_args.args[0]
        form = container.controls[1].content.controls[1].content.content.controls
        self.email = form[4].controls[1]
        self.password = form[5].controls[1]
        self.remember = form[6].controls[0]
        self.button = form[7]

    async def test_login_validates_required_fields(self):
        await self.button.on_click(None)
        self.assertEqual(self.email.error, "Preencha seu E-mail")
        self.email.value = "teste@example.com"
        await self.button.on_click(None)
        self.assertIsNone(self.email.error)
        self.assertEqual(self.password.error, "Preencha sua Senha")

    async def test_login_and_pdv_start_maximized(self):
        self.assertTrue(self.page.window.maximized)
        self.assertTrue(self.page.window.resizable)
        page = MagicMock()
        page.window.center = AsyncMock()
        with patch.object(pdv, "App") as app:
            await pdv.main(page)
        app.assert_called_once_with(page)
        page.window.center.assert_awaited_once()
        self.assertIs(page.window.maximized, True)
        page.update.assert_called_once()

    async def test_incorrect_password_does_not_open_pdv(self):
        self.email.value = "teste@example.com"
        self.password.value = "errada"
        with patch.object(login, "DB_PATH", self.db), patch.object(login.subprocess, "Popen") as process:
            await self.button.on_click(None)
        self.assertEqual(self.email.error, "E-mail ou senha incorretos")
        self.assertEqual(self.password.value, "")
        process.assert_not_called()
        self.page.window.close.assert_not_awaited()

    async def test_inactive_user_cannot_log_in(self):
        login.ensure_user_status(self.db)
        with closing(sqlite3.connect(self.db)) as conn:
            conn.execute("UPDATE cadastros_Usuarios SET ativo=0 WHERE id=1")
            conn.commit()
        self.email.value = "teste@example.com"
        self.password.value = "senha"
        with patch.object(login, "DB_PATH", self.db), patch.object(login.subprocess, "Popen") as process:
            await self.button.on_click(None)
        self.assertEqual(self.email.error, "E-mail ou senha incorretos")
        process.assert_not_called()

    async def test_success_starts_pdv_with_project_working_directory(self):
        self.email.value = "teste@example.com"
        self.password.value = "senha"
        with (
            patch.object(login, "BASE_DIR", self.base),
            patch.object(login, "DB_PATH", self.db),
            patch.object(login.subprocess, "Popen") as process,
        ):
            await self.button.on_click(None)
        process.assert_called_once_with(
            [sys.executable, "-m", "principal.pdv"], cwd=self.base
        )
        self.page.window.close.assert_awaited_once()
        with (self.base / "temp_user_info.json").open(encoding="utf-8") as file:
            self.assertEqual(json.load(file)["id"], 1)

    async def test_logout_restarts_login_with_same_interpreter(self):
        app = App.__new__(App)
        app.page = self.page
        app.sale_in_progress = False
        with patch("principal.pdv.subprocess.Popen") as process:
            await app.closepdv(None)
        process.assert_called_once_with(
            [sys.executable, str(login.BASE_DIR / "login.py")], cwd=login.BASE_DIR
        )
        self.page.window.close.assert_awaited_once()

    async def test_remember_email_only_after_success(self):
        self.email.value = "teste@example.com"
        self.password.value = "senha"
        self.remember.value = True
        with (
            patch.object(login, "BASE_DIR", self.base),
            patch.object(login, "DB_PATH", self.db),
            patch.object(login.subprocess, "Popen"),
        ):
            await self.button.on_click(None)
        with self.preferences.open(encoding="utf-8") as file:
            self.assertEqual(json.load(file), {"email": "teste@example.com"})
        page = MagicMock()
        page.width = 1100
        page.window.center = AsyncMock()
        await login.main(page)
        form = page.add.call_args.args[0].controls[1].content.controls[1].content.content.controls
        self.assertEqual(form[4].controls[1].value, "teste@example.com")
        self.assertTrue(form[6].controls[0].value)
        self.assertEqual(form[5].controls[1].value, "")

    async def test_unchecking_remember_removes_saved_email_after_login(self):
        self.preferences.write_text('{"email": "teste@example.com"}', encoding="utf-8")
        self.email.value = "teste@example.com"
        self.password.value = "senha"
        with (
            patch.object(login, "BASE_DIR", self.base),
            patch.object(login, "DB_PATH", self.db),
            patch.object(login.subprocess, "Popen"),
        ):
            await self.button.on_click(None)
        self.assertFalse(self.preferences.exists())

    async def test_password_help_explains_how_to_recover_access(self):
        form = self.page.add.call_args.args[0].controls[1].content.controls[1].content.content.controls
        form[6].controls[1].on_click(None)
        dialog = self.page.show_dialog.call_args.args[0]
        self.assertIn("gerente ou administrador", dialog.content.value)

    async def test_invalid_saved_preferences_are_reported(self):
        self.preferences.write_text("{", encoding="utf-8")
        page = MagicMock()
        page.width = 1100
        page.window.center = AsyncMock()
        await login.main(page)
        form = page.add.call_args.args[0].controls[1].content.controls[1].content.content.controls
        self.assertIn("Não foi possível carregar", form[4].controls[1].error)

    async def test_small_windows_hide_decorative_panel(self):
        layout = self.page.add.call_args.args[0]
        brand = layout.controls[1].content.controls[0].content.controls[0]
        self.assertTrue(layout.controls[0].visible)
        self.assertFalse(brand.visible)
        self.page.width = 700
        self.page.on_resize(None)
        self.assertFalse(layout.controls[0].visible)
        self.assertTrue(brand.visible)
        self.page.width = 1100
        self.page.on_resize(None)
        self.assertTrue(layout.controls[0].visible)
        self.assertFalse(brand.visible)


if __name__ == "__main__":
    unittest.main()
