import json
import os
import time
from importlib.resources import files
from typing import Any
from urllib.parse import urlsplit

import requests
import Firebase


class FirebaseAuthError(Exception):
    """Expected authentication or API error safe to display in the app."""


class FirebaseAuthClient:
    def __init__(self):
        self._api_key: str | None = None
        self._id_token: str | None = None
        self._refresh_token: str | None = None
        self._expires_at = 0.0

    def api_base_url(self) -> str:
        api_url = os.getenv("MEU_CONSULTORIO_API_URL")
        if not api_url:
            try:
                config = json.loads(
                    files(Firebase)
                    .joinpath("app_config.json")
                    .read_text(encoding="utf-8")
                )
                if not isinstance(config, dict):
                    raise FirebaseAuthError(
                        "A configuração do endereço da API está inválida."
                    )
                api_url = config.get("api_base_url", "")
            except (OSError, KeyError, json.JSONDecodeError) as erro:
                raise FirebaseAuthError(
                    "Não foi possível carregar o endereço configurado da API."
                ) from erro
        if not isinstance(api_url, str) or not api_url.strip():
            raise FirebaseAuthError(
                "Configure a URL HTTPS da API em Firebase/app_config.json antes de entrar."
            )
        return _api_endpoint(api_url, "")

    def sign_in(self, email: str, password: str) -> None:
        if not email.strip() or not password:
            raise FirebaseAuthError("Informe seu e-mail e sua senha.")

        payload = self._post_firebase(
            "accounts:signInWithPassword",
            {"email": email.strip(), "password": password, "returnSecureToken": True},
        )
        self._id_token = payload.get("idToken")
        self._refresh_token = payload.get("refreshToken")
        if not self._id_token or not self._refresh_token:
            self.sign_out()
            raise FirebaseAuthError("O Firebase não retornou uma sessão válida.")
        self._expires_at = time.monotonic() + int(payload.get("expiresIn", "3600"))

    def send_password_reset(self, email: str) -> None:
        if not email.strip():
            raise FirebaseAuthError("Informe o e-mail da conta.")

        self._post_firebase(
            "accounts:sendOobCode",
            {"requestType": "PASSWORD_RESET", "email": email.strip()},
        )

    def id_token(self) -> str:
        if not self._id_token or not self._refresh_token:
            raise FirebaseAuthError("Entre novamente para continuar.")
        if self._expires_at > time.monotonic() + 60:
            return self._id_token

        try:
            payload = self._post_firebase(
                "securetoken.googleapis.com/v1/token",
                {"grant_type": "refresh_token", "refresh_token": self._refresh_token},
                query_key=True,
                form_encoded=True,
            )
        except FirebaseAuthError:
            self.sign_out()
            raise

        self._id_token = payload.get("id_token")
        self._refresh_token = payload.get("refresh_token", self._refresh_token)
        if not self._id_token:
            self.sign_out()
            raise FirebaseAuthError("Não foi possível renovar a sessão Firebase.")
        self._expires_at = time.monotonic() + int(payload.get("expires_in", "3600"))
        return self._id_token

    def verify_administrator(self, api_url: str) -> dict[str, Any]:
        url = _api_endpoint(api_url, "/auth/me")
        try:
            response = requests.get(
                url,
                headers={"Authorization": f"Bearer {self.id_token()}"},
                timeout=15,
            )
        except requests.RequestException as erro:
            raise FirebaseAuthError(
                "Não foi possível conectar à API. Verifique o endereço e a conexão."
            ) from erro

        if response.status_code == 401:
            raise FirebaseAuthError("A sessão expirou. Entre novamente.")
        if response.status_code == 403:
            raise FirebaseAuthError(
                "Esta conta ainda não tem permissão de administradora."
            )
        if not response.ok:
            raise FirebaseAuthError(
                f"A API não conseguiu validar o acesso (HTTP {response.status_code})."
            )
        try:
            result = response.json()
        except requests.JSONDecodeError as erro:
            raise FirebaseAuthError("A API retornou uma resposta inválida.") from erro
        if not isinstance(result, dict):
            raise FirebaseAuthError("A API retornou uma resposta inválida.")
        if result.get("role") != "admin":
            raise FirebaseAuthError(
                "Esta conta ainda não tem permissão de administradora."
            )
        return result

    def sign_out(self, api_url: str | None = None) -> None:
        if api_url and self._id_token:
            try:
                response = requests.post(
                    _api_endpoint(api_url, "/auth/logout"),
                    headers={"Authorization": f"Bearer {self.id_token()}"},
                    timeout=15,
                )
            except (FirebaseAuthError, requests.RequestException) as erro:
                self._clear_session()
                raise FirebaseAuthError(
                    "A sessão foi encerrada neste dispositivo, mas não foi possível "
                    "revogá-la no servidor."
                ) from erro
            if not response.ok:
                self._clear_session()
                raise FirebaseAuthError(
                    "A sessão foi encerrada neste dispositivo, mas não foi possível "
                    "revogá-la no servidor."
                )
        self._clear_session()

    def _post_firebase(
        self,
        endpoint: str,
        payload: dict[str, Any],
        *,
        query_key: bool = False,
        form_encoded: bool = False,
    ) -> dict[str, Any]:
        api_key = self._firebase_api_key()
        if query_key:
            url = f"https://{endpoint}?key={api_key}"
        else:
            url = f"https://identitytoolkit.googleapis.com/v1/{endpoint}?key={api_key}"

        try:
            response = requests.post(
                url,
                data=payload if form_encoded else None,
                json=None if form_encoded else payload,
                timeout=15,
            )
        except requests.RequestException as erro:
            raise FirebaseAuthError(
                "Não foi possível conectar ao serviço de autenticação Firebase."
            ) from erro

        try:
            result = response.json()
        except requests.JSONDecodeError as erro:
            raise FirebaseAuthError(
                "O serviço de autenticação retornou uma resposta inválida."
            ) from erro
        if not response.ok:
            message = (
                result.get("error", {}).get("message", "")
                if isinstance(result, dict)
                else ""
            )
            if message in {"INVALID_LOGIN_CREDENTIALS", "EMAIL_NOT_FOUND", "INVALID_PASSWORD"}:
                raise FirebaseAuthError("E-mail ou senha incorretos.")
            if message == "USER_DISABLED":
                raise FirebaseAuthError("Esta conta está desativada.")
            if message == "WEAK_PASSWORD":
                raise FirebaseAuthError("A senha precisa ter pelo menos 6 caracteres.")
            raise FirebaseAuthError(
                "Não foi possível concluir a operação no Firebase. "
                "Verifique a configuração e tente novamente."
            )
        if not isinstance(result, dict):
            raise FirebaseAuthError(
                "O serviço de autenticação retornou uma resposta inválida."
            )
        return result

    def _firebase_api_key(self) -> str:
        if self._api_key:
            return self._api_key

        api_key = os.getenv("FIREBASE_WEB_API_KEY")
        if not api_key:
            try:
                config = json.loads(
                    files(Firebase)
                    .joinpath("google-services.json")
                    .read_text(encoding="utf-8")
                )
                api_key = config["client"][0]["api_key"][0]["current_key"]
            except (OSError, KeyError, IndexError, json.JSONDecodeError) as erro:
                raise FirebaseAuthError(
                    "Configure a chave pública Firebase no app ou em "
                    "FIREBASE_WEB_API_KEY."
                ) from erro
        if not isinstance(api_key, str) or not api_key.strip():
            raise FirebaseAuthError("A chave pública Firebase está inválida.")
        self._api_key = api_key.strip()
        return self._api_key

    def _clear_session(self) -> None:
        self._id_token = None
        self._refresh_token = None
        self._expires_at = 0.0


def _api_endpoint(api_url: str, path: str) -> str:
    parsed = urlsplit(api_url.strip())
    local_http = parsed.scheme.lower() == "http" and parsed.hostname in {
        "localhost",
        "127.0.0.1",
        "::1",
    }
    if (
        (parsed.scheme.lower() != "https" and not local_http)
        or not parsed.hostname
        or parsed.username
        or parsed.password
        or parsed.query
        or parsed.fragment
    ):
        raise FirebaseAuthError(
            "Informe a URL HTTPS da API (HTTP só é permitido em localhost)."
        )
    return f"{api_url.strip().rstrip('/')}{path}"
