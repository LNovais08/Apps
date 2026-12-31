"""Sessões de acesso: tokens opacos, guardados somente como hash."""

import hashlib
import secrets
import sqlite3
import time

SESSION_LIFETIME_SECONDS = 8 * 60 * 60


def create_sessions_table(connection: sqlite3.Connection) -> None:
    connection.execute(
        """
        CREATE TABLE IF NOT EXISTS sessions (
            token_hash TEXT PRIMARY KEY,
            user_id INTEGER NOT NULL REFERENCES users (id) ON DELETE CASCADE,
            expires_at INTEGER NOT NULL
        )
        """
    )


def _token_hash(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def issue_token(connection: sqlite3.Connection, user_id: int) -> str:
    token = secrets.token_urlsafe(32)
    now = int(time.time())
    connection.execute("DELETE FROM sessions WHERE expires_at <= ?", (now,))
    connection.execute(
        "INSERT INTO sessions (token_hash, user_id, expires_at) VALUES (?, ?, ?)",
        (_token_hash(token), user_id, now + SESSION_LIFETIME_SECONDS),
    )
    return token


def find_user_id(connection: sqlite3.Connection, token: str) -> int | None:
    row = connection.execute(
        "SELECT user_id FROM sessions WHERE token_hash = ? AND expires_at > ?",
        (_token_hash(token), int(time.time())),
    ).fetchone()
    return None if row is None else row["user_id"]


def revoke_token(connection: sqlite3.Connection, token: str) -> None:
    connection.execute(
        "DELETE FROM sessions WHERE token_hash = ?", (_token_hash(token),)
    )
