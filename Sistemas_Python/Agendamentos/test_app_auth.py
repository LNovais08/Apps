from types import SimpleNamespace
from unittest.mock import patch

import flet as ft

from app import main
from auth_client import FirebaseAuthClient


class PaginaFalsa:
    def __init__(self):
        self.platform = ft.PagePlatform.WINDOWS
        self.window = SimpleNamespace()
        self.controls = []
        self.width = 1200

    def add(self, *controls):
        self.controls.extend(controls)


def test_app_starts_on_login_without_mounting_internal_screens():
    page = PaginaFalsa()

    with (
        patch.object(FirebaseAuthClient, "api_base_url", return_value=""),
        patch.dict("os.environ", {"MEU_CONSULTORIO_API_URL": ""}),
    ):
        main(page)

    assert page.title == "Meu Consultório"
    assert len(page.controls) == 1
    login = page.controls[0]
    fields = login.content.content.controls
    assert any(
        isinstance(control, ft.TextField) and control.label == "E-mail"
        for control in fields
    )
    assert any(
        isinstance(control, ft.TextField) and control.label == "Senha"
        for control in fields
    )
    assert next(
        control for control in fields if isinstance(control, ft.Button)
    ).disabled
