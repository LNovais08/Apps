import csv
import io
import sqlite3
from contextlib import closing
from dataclasses import dataclass
from datetime import date
from decimal import Decimal
from pathlib import Path

import unidecode
from pdv_utils import parse_money


@dataclass(frozen=True)
class Product:
    id: int
    name: str
    category: str
    price: Decimal
    quantity: int
    expiry: str
    active: bool


def list_products(db_path: Path, search: str = "", category: str = "",
                  active: bool = True, order: str = "name") -> list[Product]:
    orders = {"name": "Produto COLLATE NOCASE, id", "stock": "Quantidade, Produto COLLATE NOCASE, id",
              "code": "id"}
    if order not in orders:
        raise ValueError("Ordenação inválida")
    term = unidecode.unidecode(search.strip())
    with closing(sqlite3.connect(db_path)) as conn:
        rows = conn.execute(
            "SELECT id, Produto, Categoria, Valor_Unitario, Quantidade, Validade, Ativo FROM Estoque "
            "WHERE Ativo = ? AND (? = '' OR instr(lower(COALESCE(Produto,'')), lower(?)) > 0 "
            "OR CAST(id AS TEXT) = ?) AND (? = '' OR Categoria = ?) ORDER BY " + orders[order],
            (int(active), term, term, term, category, category),
        ).fetchall()
    return [Product(row[0], row[1] or "", row[2] or "", parse_money(row[3]),
                    int(row[4]), (row[5] or "").removeprefix("Data Selecionada: ").strip(), bool(row[6]))
            for row in rows]


def validate_product(name: str, category: str, price: str, quantity: str, expiry: str):
    name = unidecode.unidecode(name).strip()
    category = category.strip()
    if not name:
        raise ValueError("Informe o nome do produto.")
    value = parse_money(price)
    if value > Decimal("9999999999.99"):
        raise ValueError("O valor unitário é muito alto.")
    if value != value.quantize(Decimal("0.01")):
        raise ValueError("O valor unitário deve ter no máximo duas casas decimais.")
    if not quantity.strip().isdigit():
        raise ValueError("A quantidade deve ser um número inteiro não negativo.")
    if int(quantity) > 9223372036854775807:
        raise ValueError("A quantidade é muito alta.")
    try:
        expiry = date.fromisoformat(expiry.strip()).isoformat()
    except ValueError as exc:
        raise ValueError("Selecione uma data de validade válida.") from exc
    return name, category, value, int(quantity), expiry


def _insert(conn: sqlite3.Connection, values) -> None:
    name, category, price, quantity, expiry = values
    duplicate = conn.execute("SELECT id FROM Estoque WHERE lower(trim(Produto)) = lower(?)", (name,)).fetchone()
    if duplicate:
        raise ValueError(f"O produto '{name}' já está cadastrado, inclusive se estiver inativo.")
    conn.execute(
        "INSERT INTO Estoque (Produto, Categoria, Valor_Unitario, Quantidade, Data, Validade, Ativo) "
        "VALUES (?, ?, ?, ?, ?, ?, 1)",
        (name, category or None, float(price), quantity, date.today().strftime("%d/%m/%Y"), expiry),
    )


def save_product(db_path: Path, product_id: int | None, name: str, category: str, price: str,
                 quantity: str, expiry: str, original_quantity: int | None = None) -> None:
    values = validate_product(name, category, price, quantity, expiry)
    with closing(sqlite3.connect(db_path)) as conn:
        with conn:
            conn.execute("BEGIN IMMEDIATE")
            if product_id is None:
                _insert(conn, values)
            else:
                name, category, amount, quantity_value, expiry = values
                duplicate = conn.execute(
                    "SELECT 1 FROM Estoque WHERE lower(trim(Produto))=lower(?) AND id<>?",
                    (name, product_id),
                ).fetchone()
                if duplicate:
                    raise ValueError("Já existe outro produto com este nome.")
                result = conn.execute(
                    "UPDATE Estoque SET Produto=?, Categoria=?, Valor_Unitario=?, Quantidade=?, Validade=? "
                    "WHERE id=? AND Quantidade=? AND Ativo=1",
                    (name, category or None, float(amount), quantity_value, expiry, product_id, original_quantity),
                )
                if result.rowcount != 1:
                    raise ValueError("Produto alterado ou desativado. Atualize a lista antes de salvar.")


def set_product_active(db_path: Path, product_id: int, active: bool) -> None:
    with closing(sqlite3.connect(db_path)) as conn:
        with conn:
            result = conn.execute("UPDATE Estoque SET Ativo=? WHERE id=?", (int(active), product_id))
            if result.rowcount != 1:
                raise ValueError("Produto não encontrado.")


def import_products_csv(db_path: Path, data: bytes) -> int:
    try:
        text = data.decode("utf-8-sig")
    except UnicodeDecodeError as exc:
        raise ValueError("O arquivo deve estar em UTF-8.") from exc
    reader = csv.DictReader(io.StringIO(text, newline=""), delimiter=";", strict=True)
    required = {"produto", "categoria", "valor_unitario", "quantidade", "validade"}
    try:
        fieldnames = reader.fieldnames
    except csv.Error as exc:
        raise ValueError(f"Cabeçalho CSV inválido: {exc}") from exc
    if not fieldnames or set(fieldnames) != required or len(fieldnames) != len(required):
        raise ValueError("Cabeçalho CSV esperado: produto;categoria;valor_unitario;quantidade;validade")
    count = 0
    with closing(sqlite3.connect(db_path)) as conn:
        with conn:
            conn.execute("BEGIN IMMEDIATE")
            try:
                for row in reader:
                    if None in row or any(value is None for value in row.values()):
                        raise ValueError(f"Linha {reader.line_num}: número de colunas incorreto.")
                    try:
                        values = validate_product(row["produto"], row["categoria"], row["valor_unitario"],
                                                  row["quantidade"], row["validade"])
                        _insert(conn, values)
                    except ValueError as exc:
                        raise ValueError(f"Linha {reader.line_num}: {exc}") from exc
                    count += 1
            except csv.Error as exc:
                raise ValueError(f"CSV inválido na linha {reader.line_num}: {exc}") from exc
            if count == 0:
                raise ValueError("O CSV não contém produtos.")
    return count
