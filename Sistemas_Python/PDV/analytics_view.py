import csv
import io
import sqlite3
from datetime import date
from decimal import Decimal
from pathlib import Path

import flet as ft
from matplotlib.backends.backend_agg import FigureCanvasAgg
from matplotlib.figure import Figure

from dashboard import LOW_STOCK_LIMIT, Analytics, available_months, format_currency, load_analytics
from ui_layout import responsive_table


MONTHS = ("Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho",
          "Julho", "Agosto", "Setembro", "Outubro", "Novembro", "Dezembro")
GREEN = "#24684F"
TEXT = "#142032"
MUTED = "#65716C"


def chart_image(data: Analytics, pie: bool) -> bytes:
    figure = Figure(figsize=(5, 2.0) if not pie else (3.4, 2.0), dpi=120, facecolor="white")
    FigureCanvasAgg(figure)
    ax = figure.subplots()
    if pie:
        categories = sorted(((name, amount) for name, amount in data.categories.items() if amount > 0),
                            key=lambda item: item[1], reverse=True)
        if categories:
            if len(categories) > 5:
                categories = categories[:4] + [("Outras", sum((amount for _, amount in categories[4:]), Decimal("0")))]
            total = sum((amount for _, amount in categories), Decimal("0"))
            ax.pie([float(amount) for _, amount in categories],
                   colors=["#1E5141", "#2B7256", "#6BB37D", "#A9CF9D", "#CADFC3"],
                   startangle=90, counterclock=False, wedgeprops={"width": 0.42, "edgecolor": "white"})
            ax.legend([f"{name} · {amount * 100 / total:.0f}%" for name, amount in categories], loc="center left",
                      bbox_to_anchor=(0.95, 0.5), frameon=False, fontsize=8)
        else:
            ax.text(0.5, 0.5, "Sem dados detalhados", ha="center", va="center", transform=ax.transAxes)
        ax.set_aspect("equal")
        ax.axis("off")
    else:
        days = list(range(1, len(data.daily_totals) + 1))
        amounts = [float(value) for value in data.daily_totals]
        ax.plot(days, amounts, color=GREEN, linewidth=1.8)
        ax.fill_between(days, amounts, color="#BEDDCC", alpha=0.6)
        ticks = sorted(set([1, 5, 10, 15, 20, 25, len(days)]))
        ax.set_xticks(ticks, [f"{day:02d}" for day in ticks], fontsize=7, color=MUTED)
        ax.tick_params(axis="y", labelsize=7, colors=MUTED)
        ax.grid(axis="y", linestyle="--", color="#E4EBE7")
        for spine in ax.spines.values():
            spine.set_visible(False)
        ax.set_xlim(1, len(days))
        ax.set_ylim(bottom=0)
    figure.tight_layout(pad=0.7)
    buffer = io.BytesIO()
    figure.savefig(buffer, format="png")
    return buffer.getvalue()


def export_csv(data: Analytics, month: date) -> bytes:
    output = io.StringIO(newline="")
    writer = csv.writer(output, delimiter=";")
    writer.writerow(["Dashboard", month.strftime("%Y-%m")])
    writer.writerow(["Faturamento mensal", str(data.month_total)])
    writer.writerow(["Vendas no mês", data.month_count])
    writer.writerow(["Vendas sem detalhamento", data.incomplete_sales])
    writer.writerow([])
    writer.writerow(["Produto", "Categoria", "Quantidade", "Faturamento líquido", "Estoque atual"])
    for product in data.products:
        safe = lambda text: "'" + text if text.startswith(("=", "+", "-", "@", "\t", "\r")) else text
        writer.writerow([safe(product.product), safe(product.category), product.quantity,
                         str(product.revenue), product.stock if product.stock is not None else ""])
    return output.getvalue().encode("utf-8-sig")


def build_analytics_page(page: ft.Page, sidebar: ft.Container, db_path: Path,
                         name: str, picker: ft.FilePicker) -> ft.Container:
    today = date.today()
    try:
        months = available_months(db_path, today)
        initial_error = ""
    except (sqlite3.Error, ValueError) as exc:
        months = [today.replace(day=1)]
        initial_error = f"Não foi possível carregar os meses: {exc}"
    selected_month = today.replace(day=1)
    period = ft.Dropdown(
        value=selected_month.isoformat(), width=190, dense=True, text_size=12,
        options=[ft.DropdownOption(key=m.isoformat(), text=f"{MONTHS[m.month - 1]} {m.year}") for m in months],
    )
    search = ft.TextField(hint_text="Buscar produto...", prefix_icon=ft.Icons.SEARCH, width=220, dense=True)
    feedback = ft.Text(initial_error, color="#B3443D", size=12, visible=bool(initial_error))
    summary = ft.ResponsiveRow([], spacing=12, run_spacing=12)
    line_image = ft.Image(src=b"", fit=ft.BoxFit.CONTAIN, height=175, expand=True)
    pie_image = ft.Image(src=b"", fit=ft.BoxFit.CONTAIN, height=175, expand=True)
    line_subtitle = ft.Text("", size=11, color=MUTED)
    notice = ft.Text("", size=11, color=MUTED)
    table = ft.DataTable(
        columns=[ft.DataColumn(label=ft.Text(label, size=11, color=TEXT)) for label in
                 ("Produto", "Categoria", "Vendas (Qtd)", "Faturamento", "Estoque Atual", "Status")],
        rows=[], heading_row_color="#F3F6F4", column_spacing=28,
        heading_row_height=40, data_row_min_height=42, data_row_max_height=42,
    )
    current: Analytics | None = None

    def card(title: str, value: str, subtitle: str, icon: ft.IconData) -> ft.Container:
        return ft.Container(
            col={"xs": 12, "sm": 6, "xl": 3},
            content=ft.Container(
                content=ft.Column([
                    ft.Container(height=34, content=ft.Row(
                        [ft.Text(title, size=12, weight=ft.FontWeight.W_600, color=TEXT, expand=True),
                         ft.Icon(icon, color=GREEN, size=22)],
                        alignment=ft.MainAxisAlignment.SPACE_BETWEEN)),
                    ft.Text(value, size=20, weight=ft.FontWeight.BOLD, color=TEXT),
                    ft.Text(subtitle, size=11, color=MUTED),
                ], spacing=8),
                height=145, padding=16, bgcolor="white", border_radius=8,
                border=ft.Border(left=ft.BorderSide(4, GREEN),
                                 top=ft.BorderSide(1, "#DDE3E1"),
                                 right=ft.BorderSide(1, "#DDE3E1"),
                                 bottom=ft.BorderSide(1, "#DDE3E1")),
            ),
        )

    def update_products() -> None:
        if current is None:
            table.rows = []
            return
        term = (search.value or "").strip().casefold()
        rows = []
        for product in current.products:
            if term not in product.product.casefold() and term not in product.category.casefold():
                continue
            status = ("Indisponível" if product.stock is None else
                      "Estoque baixo" if product.stock <= LOW_STOCK_LIMIT else "Estoque normal")
            values = [product.product, product.category, f"{product.quantity} un",
                      format_currency(product.revenue),
                      f"{product.stock} un" if product.stock is not None else "—", status]
            rows.append(ft.DataRow(cells=[ft.DataCell(ft.Text(v, size=11, color=TEXT)) for v in values]))
        table.rows = rows

    def refresh(_event=None) -> None:
        nonlocal current
        try:
            if not period.value:
                raise ValueError("Selecione um mês")
            month = date.fromisoformat(period.value)
            current = load_analytics(db_path, month, date.today())
            comparison = (f"{(current.month_total - current.previous_month_total) * 100 / current.previous_month_total:+.1f}% vs. mês anterior"
                          if current.previous_month_total else "Sem comparação com mês anterior")
            average = current.month_total / current.month_count if current.month_count else Decimal("0")
            summary.controls = [
                card("Faturamento Mensal", format_currency(current.month_total), comparison, ft.Icons.PAYMENTS_OUTLINED),
                card("Vendas Hoje", format_currency(current.today_total), f"{current.today_count} vendas realizadas", ft.Icons.POINT_OF_SALE),
                card("Ticket Médio", format_currency(average), "Média por venda no mês", ft.Icons.SHOPPING_CART_OUTLINED),
                card("Produtos Cadastrados", str(current.product_count), "Total no estoque", ft.Icons.INVENTORY_2_OUTLINED),
            ]
            line_subtitle.value = f"Evolução do faturamento diário · {MONTHS[month.month - 1]} {month.year}"
            line_image.src = chart_image(current, False)
            pie_image.src = chart_image(current, True)
            notice.value = (f"{current.incomplete_sales} venda(s) antiga(s) sem detalhes por produto; "
                            "tabela e categorias consideram apenas vendas detalhadas."
                            if current.incomplete_sales else "Valores por produto incluem o desconto proporcional da venda.")
            update_products()
            feedback.value = initial_error
            feedback.visible = bool(initial_error)
        except (sqlite3.Error, ValueError, TypeError) as exc:
            current = None
            summary.controls = []
            table.rows = []
            line_image.src = pie_image.src = b""
            feedback.value = f"Não foi possível carregar o dashboard: {exc}"
            feedback.visible = True
        page.update()

    def filter_products(_event) -> None:
        update_products()
        page.update()

    async def export(_event) -> None:
        if current is None:
            feedback.value = "Não há dados disponíveis para exportação."
            feedback.visible = True
            page.update()
            return
        try:
            if not period.value:
                raise ValueError("Selecione um mês")
            month = date.fromisoformat(period.value)
            await picker.save_file(dialog_title="Exportar relatório", file_name=f"dashboard-{month:%Y-%m}.csv",
                                   src_bytes=export_csv(current, month))
        except (OSError, RuntimeError, ValueError) as exc:
            feedback.value = f"Não foi possível exportar o relatório: {exc}"
            feedback.visible = True
            page.update()

    period.on_select = refresh
    search.on_change = filter_products
    topbar = ft.Container(
        content=ft.Row([
            ft.Column([ft.Text("Dashboard", size=20, weight=ft.FontWeight.BOLD, color="#1E5141"),
                       ft.Text("Análise de vendas e desempenho geral", size=11, color=MUTED)], spacing=2),
            period,
            ft.OutlinedButton("Exportar Relatório", icon=ft.Icons.DOWNLOAD_OUTLINED, on_click=export),
            search,
            ft.Row([ft.Icon(ft.Icons.ACCOUNT_CIRCLE, color=GREEN), ft.Text(name, size=12, color=TEXT)], tight=True),
        ], alignment=ft.MainAxisAlignment.SPACE_BETWEEN, vertical_alignment=ft.CrossAxisAlignment.CENTER,
           wrap=True, spacing=12, run_spacing=10),
        padding=ft.Padding.symmetric(horizontal=20, vertical=12), bgcolor="white",
        border=ft.Border.only(bottom=ft.BorderSide(1, "#E4E9E6")),
    )

    def panel(title: str, subtitle: ft.Control, content: ft.Control, col: dict) -> ft.Container:
        return ft.Container(col=col, content=ft.Container(
            content=ft.Column([ft.Text(title, size=14, weight=ft.FontWeight.W_600, color=TEXT),
                               subtitle, content], spacing=4),
            height=235, bgcolor="white", padding=16, border_radius=8,
            border=ft.Border.all(1, "#DDE3E1")))

    graphs = ft.ResponsiveRow([
        panel("Receita de Vendas (Mensal)", line_subtitle, line_image, {"xs": 12, "lg": 8}),
        panel("Categorias Mais Vendidas", ft.Text("Participação no faturamento detalhado", size=11, color=MUTED),
              pie_image, {"xs": 12, "lg": 4}),
    ], spacing=12, run_spacing=12)
    table_panel = ft.Container(
        content=ft.Column([ft.Text("Top Produtos Mais Vendidos", size=14, weight=ft.FontWeight.W_600, color=TEXT),
                           ft.Text("Produtos com maior saída neste mês", size=11, color=MUTED),
                           notice, responsive_table(page, table, 700)], spacing=6),
        bgcolor="white", padding=16, border_radius=8, border=ft.Border.all(1, "#DDE3E1"),
    )
    main = ft.Container(
        content=ft.Column([topbar, ft.Container(
            content=ft.Column([feedback, summary, graphs, table_panel], spacing=16, scroll=ft.ScrollMode.AUTO),
            padding=20, expand=True)],
            spacing=0, expand=True, horizontal_alignment=ft.CrossAxisAlignment.STRETCH),
        bgcolor="#F2F6F4", expand=True,
    )
    refresh()
    return ft.Container(content=ft.Row([sidebar, main], spacing=0, expand=True), expand=True)
