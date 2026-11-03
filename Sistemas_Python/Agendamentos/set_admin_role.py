import argparse
from pathlib import Path

from dotenv import load_dotenv
from firebase_admin import auth

from notification_service import _firebase_app


def main() -> None:
    load_dotenv(Path(__file__).with_name(".env"))
    parser = argparse.ArgumentParser(
        description="Concede a permissão administrativa a uma conta Firebase existente."
    )
    parser.add_argument("--email", required=True, help="E-mail já cadastrado no Firebase")
    email = parser.parse_args().email.strip()
    if not email:
        parser.error("O e-mail não pode estar vazio.")

    usuario = auth.get_user_by_email(email, app=_firebase_app())
    claims = dict(usuario.custom_claims or {})
    claims["role"] = "admin"
    auth.set_custom_user_claims(usuario.uid, claims, app=_firebase_app())
    auth.revoke_refresh_tokens(usuario.uid, app=_firebase_app())
    print(f"Permissão de administradora configurada para {usuario.email} ({usuario.uid}).")
    print("Sessões anteriores foram revogadas; a conta deve entrar novamente.")


if __name__ == "__main__":
    main()
