import re
import sqlite3
from contextlib import closing
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class User:
    id: int
    name: str
    phone: str
    email: str
    gender: str
    role: str
    active: bool


def ensure_user_status(db_path: Path) -> None:
    with closing(sqlite3.connect(db_path)) as conn:
        with conn:
            conn.execute("BEGIN IMMEDIATE")
            columns = {row[1].lower() for row in conn.execute("PRAGMA table_info(cadastros_Usuarios)")}
            if not columns:
                raise sqlite3.OperationalError("Tabela de usuários não encontrada")
            if "ativo" not in columns:
                conn.execute("ALTER TABLE cadastros_Usuarios ADD COLUMN ativo INTEGER NOT NULL DEFAULT 1")


def list_users(db_path: Path, search: str = "", role: str = "") -> list[User]:
    with closing(sqlite3.connect(db_path)) as conn:
        rows = conn.execute(
            "SELECT id, nome, Tel, email, sexo, grau, ativo FROM cadastros_Usuarios "
            "WHERE (? = '' OR instr(lower(COALESCE(nome, '')), lower(?)) > 0 "
            "OR instr(lower(COALESCE(email, '')), lower(?)) > 0 "
            "OR instr(lower(COALESCE(grau, '')), lower(?)) > 0) "
            "AND (? = '' OR grau = ?) ORDER BY nome COLLATE NOCASE, id",
            (search, search, search, search, role, role),
        ).fetchall()
    return [User(row[0], row[1] or "", row[2] or "", row[3] or "",
                 row[4] or "", row[5] or "", bool(row[6])) for row in rows]


def save_user(db_path: Path, actor_id: int, user_id: int | None, name: str, phone: str,
              email: str, gender: str, role: str, password: str) -> None:
    name, phone, email = name.strip(), phone.strip(), email.strip()
    if not name or not phone or not email or gender not in ("Feminino", "Masculino") or role not in ("Admin", "Funcionário"):
        raise ValueError("Preencha nome, telefone, e-mail, gênero e perfil válidos.")
    if not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email):
        raise ValueError("Informe um e-mail válido.")
    if len(re.sub(r"\D", "", phone)) not in (10, 11):
        raise ValueError("Informe um telefone com DDD.")
    if user_id is None and not password:
        raise ValueError("Informe uma senha para o novo usuário.")
    if user_id == actor_id and role != "Admin":
        raise ValueError("Não é permitido alterar seu próprio perfil de administrador.")
    with closing(sqlite3.connect(db_path)) as conn:
        with conn:
            conn.execute("BEGIN IMMEDIATE")
            duplicate = conn.execute(
                "SELECT 1 FROM cadastros_Usuarios WHERE lower(trim(email)) = lower(?) "
                "AND (? IS NULL OR id <> ?) LIMIT 1", (email, user_id, user_id),
            ).fetchone()
            if duplicate:
                raise ValueError("Este e-mail já está cadastrado.")
            if user_id is None:
                conn.execute(
                    "INSERT INTO cadastros_Usuarios (nome, Tel, email, sexo, grau, senha, ativo) "
                    "VALUES (?, ?, ?, ?, ?, ?, 1)", (name, phone, email, gender, role, password),
                )
            else:
                protect_last_admin(conn, user_id, role == "Admin")
                result = conn.execute(
                    "UPDATE cadastros_Usuarios SET nome=?, Tel=?, email=?, sexo=?, grau=?, "
                    "senha=CASE WHEN ? = '' THEN senha ELSE ? END WHERE id=?",
                    (name, phone, email, gender, role, password, password, user_id),
                )
                if result.rowcount != 1:
                    raise ValueError("Usuário não encontrado.")


def protect_last_admin(conn: sqlite3.Connection, user_id: int, retaining_admin: bool) -> None:
    if retaining_admin:
        return
    user = conn.execute("SELECT grau, ativo FROM cadastros_Usuarios WHERE id=?", (user_id,)).fetchone()
    if user and user[0] == "Admin" and user[1]:
        count = conn.execute("SELECT COUNT(*) FROM cadastros_Usuarios WHERE grau='Admin' AND ativo=1").fetchone()[0]
        if count <= 1:
            raise ValueError("É necessário manter pelo menos um administrador ativo.")


def set_active(db_path: Path, actor_id: int, user_id: int, active: bool) -> None:
    if actor_id == user_id and not active:
        raise ValueError("Não é permitido desativar seu próprio usuário.")
    with closing(sqlite3.connect(db_path)) as conn:
        with conn:
            conn.execute("BEGIN IMMEDIATE")
            protect_last_admin(conn, user_id, active)
            result = conn.execute("UPDATE cadastros_Usuarios SET ativo=? WHERE id=?", (int(active), user_id))
            if result.rowcount != 1:
                raise ValueError("Usuário não encontrado.")
