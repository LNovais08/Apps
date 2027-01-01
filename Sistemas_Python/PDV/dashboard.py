import sqlite3
from contextlib import closing
from dataclasses import dataclass
from datetime import date, timedelta
from decimal import Decimal, ROUND_DOWN, ROUND_HALF_EVEN
from pathlib import Path

from pdv_utils import parse_money


LOW_STOCK_LIMIT = 5


@dataclass(frozen=True)
class Sale:
    id: int
    date: str
    time: str | None
    customer: str | None
    item_count: int | None
    total: Decimal
    payment: str | None
    status: str


@dataclass(frozen=True)
class DashboardData:
    sales_total: Decimal
    sales_count: int
    previous_total: Decimal
    low_stock_count: int
    recent_sales: list[Sale]


def ensure_sale_columns(db_path: Path) -> None:
    with closing(sqlite3.connect(db_path)) as conn:
        with conn:
            conn.execute("BEGIN IMMEDIATE")
            columns = {row[1].lower() for row in conn.execute("PRAGMA table_info(Vendas)")}
            if not columns:
                raise sqlite3.OperationalError("Tabela Vendas não encontrada")
            for name, kind in (
                ("Horario", "TEXT"),
                ("Forma_Pagamento", "TEXT"),
                ("Quantidade_Itens", "INTEGER"),
            ):
                if name.lower() not in columns:
                    conn.execute(f"ALTER TABLE Vendas ADD COLUMN {name} {kind}")
            stock_columns = {row[1].lower() for row in conn.execute("PRAGMA table_info(Estoque)")}
            if not stock_columns:
                raise sqlite3.OperationalError("Tabela Estoque não encontrada")
            if "categoria" not in stock_columns:
                conn.execute("ALTER TABLE Estoque ADD COLUMN Categoria TEXT")
            if "ativo" not in stock_columns:
                conn.execute("ALTER TABLE Estoque ADD COLUMN Ativo INTEGER NOT NULL DEFAULT 1")
            conn.execute(
                "CREATE TABLE IF NOT EXISTS Itens_Venda ("
                "id INTEGER PRIMARY KEY, venda_id INTEGER NOT NULL, produto_id INTEGER, "
                "produto TEXT NOT NULL, categoria TEXT, quantidade INTEGER NOT NULL, "
                "valor_total TEXT NOT NULL, FOREIGN KEY(venda_id) REFERENCES Vendas(id))"
            )


@dataclass(frozen=True)
class ProductSales:
    product: str
    category: str
    quantity: int
    revenue: Decimal
    stock: int | None


@dataclass(frozen=True)
class Analytics:
    month_total: Decimal
    previous_month_total: Decimal
    today_total: Decimal
    today_count: int
    month_count: int
    product_count: int
    daily_totals: list[Decimal]
    products: list[ProductSales]
    categories: dict[str, Decimal]
    incomplete_sales: int


def save_sale_items(conn: sqlite3.Connection, sale_id: int, items: list, total: Decimal) -> None:
    """Store the sale's paid total proportionally, preserving every cent."""
    gross = [parse_money(item[2]) * parse_money(item[3]) for item in items]
    paid_cents = int((total * 100).quantize(Decimal("1"), rounding=ROUND_HALF_EVEN))
    subtotal = sum(gross, Decimal("0"))
    shares = [Decimal(paid_cents) * value / subtotal for value in gross] if subtotal else [Decimal(0)] * len(items)
    cents = [int(value.to_integral_value(rounding=ROUND_DOWN)) for value in shares]
    for index in sorted(range(len(items)), key=lambda i: shares[i] - cents[i], reverse=True)[:paid_cents - sum(cents)]:
        cents[index] += 1
    for item, amount in zip(items, cents):
        stock = conn.execute(
            "SELECT id, Categoria FROM Estoque WHERE id = ?", (item[0],)
        ).fetchone()
        if stock is None:
            raise ValueError(f"Produto não encontrado no estoque: {item[1]}")
        conn.execute(
            "INSERT INTO Itens_Venda (venda_id, produto_id, produto, categoria, quantidade, valor_total) "
            "VALUES (?, ?, ?, ?, ?, ?)",
            (sale_id, stock[0], item[1], stock[1], int(item[2]), str(Decimal(amount) / 100)),
        )


def load_analytics(db_path: Path, month: date, today: date) -> Analytics:
    first = month.replace(day=1)
    next_month = (first.replace(day=28) + timedelta(days=4)).replace(day=1)
    previous = (first - timedelta(days=1)).replace(day=1)
    daily = [Decimal("0") for _ in range((next_month - first).days)]
    month_total = previous_total = today_total = Decimal("0")
    month_count = today_count = incomplete = 0
    with closing(sqlite3.connect(db_path)) as conn:
        paid = conn.execute(
            "SELECT id, substr(Data, 1, 10), Valor_Total, "
            "EXISTS (SELECT 1 FROM Itens_Venda i WHERE i.venda_id = Vendas.id) "
            "FROM Vendas WHERE TRIM(Estado) = 'Pago' AND "
            "((substr(Data, 1, 10) >= ? AND substr(Data, 1, 10) < ?) OR substr(Data, 1, 10) = ?)",
            (previous.isoformat(), next_month.isoformat(), today.isoformat()),
        ).fetchall()
        products_count = conn.execute("SELECT COUNT(*) FROM Estoque WHERE Ativo=1").fetchone()[0]
        rows = conn.execute(
            "SELECT i.produto, COALESCE(NULLIF(TRIM(i.categoria), ''), 'Sem categoria'), "
            "i.quantidade, i.valor_total, e.Quantidade "
            "FROM Itens_Venda i JOIN Vendas v ON v.id = i.venda_id "
            "LEFT JOIN Estoque e ON e.id = i.produto_id "
            "WHERE TRIM(v.Estado) = 'Pago' AND substr(v.Data, 1, 10) >= ? AND substr(v.Data, 1, 10) < ?",
            (first.isoformat(), next_month.isoformat()),
        ).fetchall()
    for _, day, value, has_items in paid:
        amount = parse_stored_total(value)
        if day == today.isoformat():
            today_total += amount
            today_count += 1
        if previous.isoformat() <= day < first.isoformat():
            previous_total += amount
        if first.isoformat() <= day < next_month.isoformat():
            month_total += amount
            month_count += 1
            daily[date.fromisoformat(day).day - 1] += amount
            incomplete += not has_items
    grouped: dict[tuple[str, str, int | None], tuple[int, Decimal]] = {}
    categories: dict[str, Decimal] = {}
    for product, category, quantity, value, stock in rows:
        revenue = parse_stored_total(value)
        key = (product, category, stock)
        old_quantity, old_revenue = grouped.get(key, (0, Decimal("0")))
        grouped[key] = (old_quantity + quantity, old_revenue + revenue)
        categories[category] = categories.get(category, Decimal("0")) + revenue
    products = [ProductSales(name, category, quantity, revenue, stock)
                for (name, category, stock), (quantity, revenue) in grouped.items()]
    products.sort(key=lambda product: (-product.quantity, product.product.casefold()))
    return Analytics(month_total, previous_total, today_total, today_count, month_count,
                     products_count, daily, products, categories, incomplete)


def available_months(db_path: Path, today: date) -> list[date]:
    with closing(sqlite3.connect(db_path)) as conn:
        rows = conn.execute(
            "SELECT DISTINCT substr(Data, 1, 7) FROM Vendas "
            "WHERE TRIM(Estado) = 'Pago' AND date(substr(Data, 1, 10)) IS NOT NULL"
        ).fetchall()
    months = {today.replace(day=1)}
    for (value,) in rows:
        months.add(date.fromisoformat(value + "-01"))
    return sorted(months, reverse=True)


def load_dashboard(db_path: Path, today: date, search: str = "") -> DashboardData:
    yesterday = today - timedelta(days=1)
    with closing(sqlite3.connect(db_path)) as conn:
        paid = conn.execute(
            "SELECT Data, Valor_Total FROM Vendas "
            "WHERE TRIM(Estado) = 'Pago' AND substr(Data, 1, 10) IN (?, ?)",
            (today.isoformat(), yesterday.isoformat()),
        ).fetchall()
        low_stock_count = conn.execute(
            "SELECT COUNT(*) FROM Estoque WHERE Ativo=1 AND Quantidade <= ?", (LOW_STOCK_LIMIT,)
        ).fetchone()[0]
        query = """
            SELECT id, Data, Horario, Cliente, Quantidade_Itens,
                   Valor_Total, Forma_Pagamento, Estado
            FROM Vendas
            WHERE (? = '' OR CAST(id AS TEXT) LIKE ? OR COALESCE(Cliente, '') LIKE ?
                   OR COALESCE(Compras, '') LIKE ?)
            ORDER BY id DESC LIMIT 5
        """
        pattern = f"%{search.strip()}%"
        records = conn.execute(query, (search.strip(), pattern, pattern, pattern)).fetchall()

    totals = {today.isoformat(): Decimal("0"), yesterday.isoformat(): Decimal("0")}
    count = 0
    for sale_date, total in paid:
        day = sale_date[:10]
        totals[day] += parse_stored_total(total)
        if day == today.isoformat():
            count += 1
    sales = [
        Sale(sale_id, str(sale_date or ""), time, customer, items, parse_stored_total(total), payment, status)
        for sale_id, sale_date, time, customer, items, total, payment, status in records
    ]
    return DashboardData(totals[today.isoformat()], count, totals[yesterday.isoformat()], low_stock_count, sales)


def parse_stored_total(value) -> Decimal:
    if isinstance(value, str) and value.startswith("Total:"):
        value = value.removeprefix("Total:").strip()
    return parse_money(value)


def format_currency(amount: Decimal) -> str:
    value = f"{amount:,.2f}".replace(",", "_").replace(".", ",").replace("_", ".")
    return f"R$ {value}"
