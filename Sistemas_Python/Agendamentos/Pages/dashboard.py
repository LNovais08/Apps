import calendar
import datetime
import sqlite3
from pathlib import Path
import flet as ft

from database import buscar_arrecadacao_por_dia


def _get_db_path() -> Path:
    return Path(__file__).resolve().parent.parent / "db" / "clinica.db"


def _contar_registros(tabela: str, campo: str = "id") -> int:
    conexao = sqlite3.connect(_get_db_path())
    cursor = conexao.cursor()
    cursor.execute(f"SELECT COUNT({campo}) FROM {tabela}")
    resultado = cursor.fetchone()[0]
    conexao.close()
    return resultado or 0


def _contar_status(status: str) -> int:
    conexao = sqlite3.connect(_get_db_path())
    cursor = conexao.cursor()
    cursor.execute(
        "SELECT COUNT(*) FROM consultas WHERE UPPER(status) = ?",
        (status.upper(),),
    )
    resultado = cursor.fetchone()[0]
    conexao.close()
    return resultado or 0


def build_dashboard_page(page: ft.Page):
    total_consultas = _contar_registros("consultas")
    total_pacientes = _contar_registros("pacientes")
    pendentes = _contar_status("pendente")
    confirmadas = _contar_status("confirmada")
    atendidas = _contar_status("atendida")
    canceladas = _contar_status("cancelada")
    total_consultas_texto = ft.Text(
        str(total_consultas),
        size=28,
        weight=ft.FontWeight.BOLD,
        color=ft.Colors.BLUE_700,
    )
    confirmadas_texto = ft.Text(
        str(confirmadas),
        size=28,
        weight=ft.FontWeight.BOLD,
        color=ft.Colors.GREEN_700,
    )
    pendentes_texto = ft.Text(
        str(pendentes),
        size=28,
        weight=ft.FontWeight.BOLD,
        color=ft.Colors.ORANGE_700,
    )
    atendidas_texto = ft.Text(
        str(atendidas),
        size=28,
        weight=ft.FontWeight.BOLD,
        color=ft.Colors.BLUE_700,
    )
    canceladas_texto = ft.Text(
        str(canceladas),
        size=28,
        weight=ft.FontWeight.BOLD,
        color=ft.Colors.RED_700,
    )
    status_atualizacao = ft.Text(visible=False, size=12)

    def atualizar_statuses(e=None):
        try:
            contagens = {
                "consultas": _contar_registros("consultas"),
                "confirmadas": _contar_status("confirmada"),
                "pendentes": _contar_status("pendente"),
                "atendidas": _contar_status("atendida"),
                "canceladas": _contar_status("cancelada"),
            }
        except sqlite3.Error as erro:
            status_atualizacao.value = f"Não foi possível atualizar os status: {erro}"
            status_atualizacao.color = ft.Colors.RED_700
            status_atualizacao.visible = True
            page.update()
            return

        total_consultas_texto.value = str(contagens["consultas"])
        confirmadas_texto.value = str(contagens["confirmadas"])
        pendentes_texto.value = str(contagens["pendentes"])
        atendidas_texto.value = str(contagens["atendidas"])
        canceladas_texto.value = str(contagens["canceladas"])
        status_atualizacao.value = "Todos os status das consultas foram atualizados."
        status_atualizacao.color = ft.Colors.GREEN_700
        status_atualizacao.visible = True
        page.update()

    hoje = datetime.date.today()
    dias_no_mes = calendar.monthrange(hoje.year, hoje.month)[1]
    arrecadacao_por_dia = {
        int(data_consulta[-2:]): (
            float(valor_total or 0),
            int(total_consultas_dia),
            int(consultas_com_valor),
        )
        for data_consulta, valor_total, total_consultas_dia, consultas_com_valor
        in buscar_arrecadacao_por_dia(hoje.year, hoje.month)
    }
    total_arrecadado = sum(dados[0] for dados in arrecadacao_por_dia.values())
    consultas_sem_valor = sum(
        total_dia - com_valor
        for _, total_dia, com_valor in arrecadacao_por_dia.values()
    )
    maior_valor_diario = max(
        (dados[0] for dados in arrecadacao_por_dia.values()),
        default=0,
    )
    largura_tela = page.width or 1200
    largura_barra = (
        max(
            22,
            min(
                42,
                (largura_tela - 330 - (dias_no_mes - 1) * 2) / dias_no_mes,
            ),
        )
        if largura_tela >= 900
        else 42
    )
    barras_arrecadacao = []
    for dia in range(1, dias_no_mes + 1):
        valor_dia, total_dia, com_valor = arrecadacao_por_dia.get(dia, (0, 0, 0))
        altura_barra = (
            max(2, 140 * valor_dia / maior_valor_diario)
            if maior_valor_diario
            else 2
        )
        if com_valor:
            valor_rotulo = (
                f"{valor_dia:,.2f}"
                .replace(",", "_")
                .replace(".", ",")
                .replace("_", ".")
            )
        elif total_dia:
            valor_rotulo = "s/valor"
        else:
            valor_rotulo = ""
        dia_data = f"{dia:02d}/{hoje.month:02d}"
        barras_arrecadacao.append(
            ft.Column(
                controls=[
                    ft.Text(
                        valor_rotulo,
                        size=7 if valor_rotulo == "s/valor" else 8,
                        max_lines=1,
                        overflow=ft.TextOverflow.ELLIPSIS,
                        text_align=ft.TextAlign.CENTER,
                    ),
                    ft.Container(
                        width=max(12, largura_barra * 0.58),
                        height=max(4, altura_barra),
                        bgcolor=(
                            ft.Colors.BLUE_600
                            if valor_dia > 0
                            else ft.Colors.GREY_300
                        ),
                        border_radius=4,
                        tooltip=(
                            f"{dia_data}: R$ {valor_rotulo}; "
                            f"{com_valor} de {total_dia} consultas com valor informado"
                        ),
                    ),
                    ft.Text(f"{dia:02d}", size=9, color=ft.Colors.GREY_700),
                ],
                width=largura_barra,
                spacing=3,
                horizontal_alignment=ft.CrossAxisAlignment.CENTER,
                alignment=ft.MainAxisAlignment.END,
            )
        )

    mes_formatado = f"{hoje.month:02d}/{hoje.year}"
    texto_valores_pendentes = (
        f"{consultas_sem_valor} consulta(s) sem valor informado não entram no total."
        if consultas_sem_valor
        else "Todos os valores das consultas do mês foram informados."
    )
    grafico_arrecadacao = ft.Container(
        padding=20,
        bgcolor=ft.Colors.WHITE,
        border_radius=16,
        border=ft.Border.all(1, ft.Colors.GREY_200),
        content=ft.Column(
            controls=[
                ft.ResponsiveRow(
                    controls=[
                        ft.Container(
                            content=ft.Column(
                                controls=[
                                    ft.Text(
                                        f"Arrecadação diária — {mes_formatado}",
                                        size=19,
                                        weight=ft.FontWeight.BOLD,
                                    ),
                                    ft.Text(
                                        "Soma dos valores das consultas por dia, incluindo todos os status.",
                                        size=13,
                                        color=ft.Colors.GREY_600,
                                    ),
                                ],
                                spacing=2,
                            ),
                            col={"xs": 12, "md": 8},
                        ),
                        ft.Container(
                            content=ft.Column(
                                controls=[
                                    ft.Text("Total no mês", size=13, color=ft.Colors.GREY_600),
                                    ft.Text(
                                        f"R$ {total_arrecadado:,.2f}".replace(",", "_").replace(".", ",").replace("_", "."),
                                        size=22,
                                        weight=ft.FontWeight.BOLD,
                                        color=ft.Colors.GREEN_700,
                                    ),
                                ],
                                spacing=2,
                            ),
                            col={"xs": 12, "md": 4},
                        ),
                    ],
                    run_spacing=8,
                ),
                ft.Container(
                    height=210,
                    content=ft.Row(
                        controls=barras_arrecadacao,
                        spacing=4,
                        scroll=ft.ScrollMode.AUTO,
                        vertical_alignment=ft.CrossAxisAlignment.END,
                    ),
                ),
                ft.Text(
                    texto_valores_pendentes,
                    size=12,
                    color=ft.Colors.GREY_600,
                ),
            ],
            spacing=12,
        ),
    )

    cards = [
        ft.Container(
            content=ft.Column([
                ft.Text("Consultas", size=16, weight=ft.FontWeight.BOLD),
                total_consultas_texto,
            ], spacing=4),
            padding=20,
            bgcolor=ft.Colors.BLUE_50,
            border_radius=ft.BorderRadius.all(12),
            col={"xs": 12, "sm": 6, "lg": 2},
        ),
        ft.Container(
            content=ft.Column([
                ft.Text("Confirmadas", size=16, weight=ft.FontWeight.BOLD),
                confirmadas_texto,
            ], spacing=4),
            padding=20,
            bgcolor=ft.Colors.GREEN_50,
            border_radius=ft.BorderRadius.all(12),
            col={"xs": 12, "sm": 6, "lg": 2},
        ),
        ft.Container(
            content=ft.Column([
                ft.Text("Pendentes", size=16, weight=ft.FontWeight.BOLD),
                pendentes_texto,
            ], spacing=4),
            padding=20,
            bgcolor=ft.Colors.ORANGE_50,
            border_radius=ft.BorderRadius.all(12),
            col={"xs": 12, "sm": 6, "lg": 2},
        ),
        ft.Container(
            content=ft.Column([
                ft.Text("Atendidas", size=16, weight=ft.FontWeight.BOLD),
                atendidas_texto,
            ], spacing=4),
            padding=20,
            bgcolor=ft.Colors.BLUE_50,
            border_radius=ft.BorderRadius.all(12),
            col={"xs": 12, "sm": 6, "lg": 2},
        ),
        ft.Container(
            content=ft.Column([
                ft.Text("Canceladas", size=16, weight=ft.FontWeight.BOLD),
                canceladas_texto,
            ], spacing=4),
            padding=20,
            bgcolor=ft.Colors.RED_50,
            border_radius=ft.BorderRadius.all(12),
            col={"xs": 12, "sm": 6, "lg": 2},
        ),
        ft.Container(
            content=ft.Column([
                ft.Text("Pacientes", size=16, weight=ft.FontWeight.BOLD),
                ft.Text(str(total_pacientes), size=28, weight=ft.FontWeight.BOLD, color=ft.Colors.PURPLE_700),
            ], spacing=4),
            padding=20,
            bgcolor=ft.Colors.PURPLE_50,
            border_radius=ft.BorderRadius.all(12),
            col={"xs": 12, "sm": 6, "lg": 2},
        ),
    ]

    return ft.Container(
        expand=True,
        content=ft.Column(
            expand=True,
            scroll=ft.ScrollMode.AUTO,
            controls=[
                ft.ResponsiveRow(
                    controls=[
                        ft.Container(
                            content=ft.Text(
                                "Dashboard",
                                size=28,
                                weight=ft.FontWeight.BOLD,
                            ),
                            col={"xs": 12, "md": 8},
                        ),
                        ft.Container(
                            content=ft.Button(
                                "Atualizar todos os status",
                                icon=ft.Icons.REFRESH,
                                on_click=atualizar_statuses,
                            ),
                            col={"xs": 12, "md": 4},
                        ),
                    ],
                    run_spacing=8,
                    vertical_alignment=ft.CrossAxisAlignment.CENTER,
                ),
                status_atualizacao,
                ft.Text("Resumo rápido da clínica", color=ft.Colors.GREY_700),
                ft.ResponsiveRow(cards, spacing=12, run_spacing=12),
                grafico_arrecadacao,
                ft.Container(
                    content=ft.Text(
                        "Acompanhe o volume de consultas e a situação dos pacientes em um só lugar.",
                        size=16,
                        color=ft.Colors.GREY_700,
                    ),
                    padding=20,
                    bgcolor=ft.Colors.GREY_100,
                    border_radius=ft.BorderRadius.all(12),
                ),
            ],
            spacing=20,
        ),
    )
