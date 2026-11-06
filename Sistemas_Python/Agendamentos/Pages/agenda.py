import calendar
import datetime
import sqlite3
from decimal import Decimal, InvalidOperation
from pathlib import Path

import flet as ft

from repositories.consultas_repository import (
    atualizar_status_consulta,
    atualizar_valor_consulta,
    buscar_consultas_do_mes,
    buscar_pacientes_agenda,
    inserir_consulta,
)


def _ler_valor_monetario(texto: str) -> float:
    valor = (texto or "").replace("R$", "").replace(" ", "").strip()
    if not valor:
        raise ValueError("Informe o valor da consulta.")

    if "," in valor and "." in valor:
        if valor.rfind(",") > valor.rfind("."):
            valor = valor.replace(".", "").replace(",", ".")
        else:
            valor = valor.replace(",", "")
    elif "," in valor:
        valor = valor.replace(".", "").replace(",", ".")
    elif "." in valor:
        parte_decimal = valor.rsplit(".", 1)[-1]
        if len(parte_decimal) not in (1, 2):
            valor = valor.replace(".", "")

    try:
        valor_decimal = Decimal(valor)
    except InvalidOperation as erro:
        raise ValueError("Informe um valor válido, por exemplo: 150,00.") from erro
    if not valor_decimal.is_finite() or valor_decimal < 0:
        raise ValueError("O valor deve ser um número não negativo.")
    return float(valor_decimal)


def _formatar_valor_monetario(valor: float | None) -> str:
    if valor is None:
        return "Valor não informado"
    formatado = f"{valor:,.2f}"
    return f"R$ {formatado.replace(',', '_').replace('.', ',').replace('_', '.')}"


def _gerar_dias_do_mes(ano: int, mes: int):
    primeiro_dia = datetime.date(ano, mes, 1)
    ultimo_dia = datetime.date(ano + (mes // 12), mes % 12 + 1, 1) - datetime.timedelta(days=1) if mes < 12 else datetime.date(ano + 1, 1, 1) - datetime.timedelta(days=1)
    dias_no_mes = ultimo_dia.day
    primeiro_dia_offset = (primeiro_dia.weekday() + 1) % 7
    dias = []

    for _ in range(primeiro_dia_offset):
        dias.append({"day": 0, "is_current_month": False, "is_today": False, "appointments": []})

    hoje = datetime.date.today()
    for dia in range(1, dias_no_mes + 1):
        data = datetime.date(ano, mes, dia)
        dias.append({
            "day": dia,
            "date": data,
            "is_current_month": True,
            "is_today": data == hoje,
            "appointments": [],
        })

    while len(dias) < 42:
        dias.append({"day": 0, "is_current_month": False, "is_today": False, "appointments": []})

    return dias


def build_agenda_page(page: ft.Page):
    hoje = datetime.date.today()
    ano_atual = hoje.year
    mes_atual = hoje.month
    largura_tela = page.width or 1200
    altura_tela = page.height or 800
    tela_pequena = largura_tela < 600

    lista_consultas = ft.Column(scroll=ft.ScrollMode.AUTO, spacing=10)
    status_operacao = ft.Text(visible=False, size=12)
    calendario_dias = []
    consultas_mes = []
    calendar_view = ft.Container(content=ft.Text("Carregando calendário...", color=ft.Colors.GREY_700))

    modal_layer = ft.Container(
        visible=False,
        expand=True,
        bgcolor=ft.Colors.BLACK_26,
        alignment=ft.Alignment.CENTER,
        content=ft.Container(
            width=min(480, max(300, largura_tela - 32)),
            height=min(560, max(320, altura_tela - 32)),
            padding=16 if tela_pequena else 24,
            bgcolor=ft.Colors.WHITE,
            border_radius=24,
            border=ft.Border.all(1, ft.Colors.GREY_200),
            shadow=ft.BoxShadow(blur_radius=12, color=ft.Colors.GREY_300, offset=ft.Offset(0, 3), spread_radius=0),
            content=            ft.Column(
                controls=[],
                spacing=16,
                horizontal_alignment=ft.CrossAxisAlignment.STRETCH,
                scroll=ft.ScrollMode.AUTO,
            ),
        ),
    )

    paciente_dropdown = ft.Dropdown(
        label="Paciente",
        hint_text="Selecione um paciente cadastrado",
        options=[],
        autofocus=True,
        dense=True,
        border_radius=12,
    )

    def ajustar_horario(e=None):
        texto = (horario_field.value or "").replace(":", "")
        if len(texto) > 4:
            texto = texto[:4]
        if len(texto) >= 3:
            texto = f"{texto[:2]}:{texto[2:]}"
        horario_field.value = texto[:5]
        page.update()

    horario_field = ft.TextField(
        label="Horário",
        hint_text="Ex.: 14:30",
        expand=True,
        on_change=ajustar_horario,
        border_radius=12,
    )
    valor_field = ft.TextField(
        label="Valor da consulta (R$)",
        hint_text="Ex.: 150,00",
        keyboard_type=ft.KeyboardType.NUMBER,
        border_radius=12,
    )
    status_dropdown = ft.Dropdown(
        label="Status",
        options=[
            ft.dropdown.Option("PENDENTE"),
            ft.dropdown.Option("CONFIRMADA"),
            ft.dropdown.Option("CANCELADA"),
        ],
        dense=True,
        border_radius=12,
    )
    status_dropdown.value = "PENDENTE"
    selected_date_text = ft.Text("", color=ft.Colors.GREEN_800, weight=ft.FontWeight.BOLD)
    form_status = ft.Text("", visible=False, color=ft.Colors.GREEN_700)

    def fechar_modal(e=None):
        modal_layer.visible = False
        page.update()

    def abrir_modal(data_selecionada):
        nonlocal selected_date_text
        selected_date_text.value = f"Nova consulta para {data_selecionada.strftime('%d/%m/%Y')}"
        form_status.value = ""
        form_status.visible = False
        horario_field.value = ""
        valor_field.value = ""
        status_dropdown.value = "PENDENTE"
        paciente_dropdown.value = None
        paciente_dropdown.options.clear()
        for paciente_id, nome in buscar_pacientes_agenda():
            paciente_dropdown.options.append(ft.dropdown.Option(key=str(paciente_id), text=nome))
        modal_layer.visible = True
        page.update()

    def salvar_consulta(e=None):
        if not paciente_dropdown.value:
            form_status.value = "Selecione um paciente cadastrado."
            form_status.color = ft.Colors.RED_600
            form_status.visible = True
            page.update()
            return
        if not horario_field.value.strip():
            form_status.value = "Informe o horário da consulta."
            form_status.color = ft.Colors.RED_600
            form_status.visible = True
            page.update()
            return
        try:
            valor_consulta = _ler_valor_monetario(valor_field.value)
        except ValueError as erro:
            form_status.value = str(erro)
            form_status.color = ft.Colors.RED_600
            form_status.visible = True
            page.update()
            return

        horario_texto = (horario_field.value or "").strip()
        if len(horario_texto) == 4 and horario_texto.isdigit():
            horario_texto = f"{horario_texto[:2]}:{horario_texto[2:]}"
        if len(horario_texto) != 5 or horario_texto[2] != ":" or not horario_texto[:2].isdigit() or not horario_texto[3:].isdigit():
            form_status.value = "Informe um horário válido no formato HH:MM."
            form_status.color = ft.Colors.RED_600
            form_status.visible = True
            page.update()
            return

        horas = int(horario_texto[:2])
        minutos = int(horario_texto[3:])
        if not (0 <= horas <= 23 and 0 <= minutos <= 59):
            form_status.value = "Informe um horário válido no formato HH:MM."
            form_status.color = ft.Colors.RED_600
            form_status.visible = True
            page.update()
            return

        data_texto = selected_date_text.value.split("para ")[-1]
        data_obj = datetime.datetime.strptime(data_texto, "%d/%m/%Y").date()
        inserir_consulta(
            paciente_id=int(paciente_dropdown.value),
            data_consulta=data_obj.strftime("%Y-%m-%d"),
            horario=horario_texto,
            valor=valor_consulta,
            status=status_dropdown.value or "PENDENTE",
        )
        form_status.value = "Consulta agendada com sucesso!"
        form_status.color = ft.Colors.GREEN_700
        form_status.visible = True
        carregar_consultas()
        page.update()

    def alterar_status_consulta(consulta_id: int, novo_status: str):
        try:
            atualizada = atualizar_status_consulta(consulta_id, novo_status)
        except sqlite3.Error as erro:
            status_operacao.value = f"Não foi possível atualizar a consulta: {erro}"
            status_operacao.color = ft.Colors.RED_700
            status_operacao.visible = True
            page.update()
            return

        if not atualizada:
            status_operacao.value = "A consulta não foi encontrada."
            status_operacao.color = ft.Colors.RED_700
            status_operacao.visible = True
            page.update()
            return

        status_operacao.value = {
            "ATENDIDA": "Consulta marcada como atendida.",
            "CANCELADA": "Consulta cancelada.",
            "PENDENTE": "Consulta retornou para pendente.",
            "CONFIRMADA": "Consulta confirmada.",
        }.get(novo_status, "Status da consulta atualizado.")
        status_operacao.color = ft.Colors.GREEN_700
        status_operacao.visible = True
        carregar_consultas()

    def abrir_edicao_valor(consulta_id: int, nome: str, valor_atual: float | None):
        campo_valor = ft.TextField(
            label="Valor da consulta (R$)",
            value=(
                f"{valor_atual:.2f}".replace(".", ",")
                if valor_atual is not None
                else ""
            ),
            keyboard_type=ft.KeyboardType.NUMBER,
        )
        mensagem = ft.Text(visible=False, color=ft.Colors.RED_600)

        def salvar_valor(e=None):
            try:
                valor = _ler_valor_monetario(campo_valor.value)
                atualizada = atualizar_valor_consulta(consulta_id, valor)
            except (ValueError, sqlite3.Error) as erro:
                mensagem.value = str(erro)
                mensagem.visible = True
                page.update()
                return

            if not atualizada:
                mensagem.value = "A consulta não foi encontrada."
                mensagem.visible = True
                page.update()
                return

            page.pop_dialog()
            status_operacao.value = "Valor da consulta atualizado."
            status_operacao.color = ft.Colors.GREEN_700
            status_operacao.visible = True
            carregar_consultas()

        page.show_dialog(
            ft.AlertDialog(
                modal=True,
                title=f"Valor da consulta — {nome}",
                content=ft.Column(
                    controls=[
                        campo_valor,
                        mensagem,
                    ],
                    tight=True,
                    spacing=8,
                ),
                actions=[
                    ft.TextButton("Cancelar", on_click=lambda e: page.pop_dialog()),
                    ft.Button("Salvar", on_click=salvar_valor),
                ],
                actions_alignment=ft.MainAxisAlignment.END,
            )
        )

    def carregar_consultas(e=None):
        nonlocal consultas_mes, calendario_dias
        lista_consultas.controls.clear()
        consultas = buscar_consultas_do_mes(ano_atual, mes_atual)
        consultas_mes = consultas
        calendario_dias = _gerar_dias_do_mes(ano_atual, mes_atual)

        for item in calendario_dias:
            if item.get("day") == 0:
                continue
            data = item["date"]
            qtd = sum(1 for c in consultas_mes if c[0] == data.strftime("%Y-%m-%d"))
            item["appointments"] = [c for c in consultas_mes if c[0] == data.strftime("%Y-%m-%d")]
            item["appointment_count"] = qtd

        if not consultas:
            lista_consultas.controls.append(
                ft.Container(
                    content=ft.Text("Nenhuma consulta cadastrada para este mês.", size=16, color=ft.Colors.GREY_700),
                    padding=18,
                    bgcolor=ft.Colors.GREY_50,
                    border_radius=12,
                    border=ft.Border.all(1, ft.Colors.GREY_200),
                )
            )
        else:
            for data_consulta, horario, status, nome, consulta_id, valor in consultas:
                cor_status = ft.Colors.GREEN_600
                status_texto = str(status or "").strip().lower()
                if status_texto == "confirmada":
                    cor_status = ft.Colors.GREEN_600
                elif status_texto == "atendida":
                    cor_status = ft.Colors.BLUE_700
                elif status_texto == "pendente":
                    cor_status = ft.Colors.ORANGE_600
                elif status_texto == "cancelada":
                    cor_status = ft.Colors.RED_600

                rotulo_status = status.upper()
                largura_rotulo = max(
                    145,
                    min(
                        max(len(nome) * 9, len(rotulo_status) * 7 + 20),
                        200,
                    ),
                )
                lista_consultas.controls.append(
                    ft.Container(
                        padding=16,
                        bgcolor=ft.Colors.WHITE,
                        border_radius=14,
                        border=ft.Border.all(1, ft.Colors.GREY_200),
                        content=ft.Row(
                            controls=[
                                ft.Column(
                                    controls=[
                                        ft.Text(
                                            nome,
                                            size=16,
                                            weight=ft.FontWeight.BOLD,
                                            width=largura_rotulo,
                                            max_lines=1,
                                            overflow=ft.TextOverflow.ELLIPSIS,
                                        ),
                                        ft.Text(
                                            f"{data_consulta} • {horario}",
                                            size=13,
                                            color=ft.Colors.GREY_700,
                                            max_lines=1,
                                            overflow=ft.TextOverflow.ELLIPSIS,
                                        ),
                                        ft.Text(
                                            _formatar_valor_monetario(valor),
                                            size=13,
                                            color=ft.Colors.GREY_700,
                                            max_lines=1,
                                            overflow=ft.TextOverflow.ELLIPSIS,
                                        ),
                                        ft.Dropdown(
                                            width=largura_rotulo,
                                            value=status.upper(),
                                            options=[
                                                ft.dropdown.Option("PENDENTE"),
                                                ft.dropdown.Option("CONFIRMADA"),
                                                ft.dropdown.Option("ATENDIDA"),
                                                ft.dropdown.Option("CANCELADA"),
                                            ],
                                            dense=True,
                                            filled=True,
                                            fill_color=cor_status,
                                            color=ft.Colors.WHITE,
                                            tooltip="Atualizar status da consulta",
                                            on_select=lambda e, appointment_id=consulta_id: alterar_status_consulta(
                                                appointment_id,
                                                e.control.value,
                                            ) if e.control.value else None,
                                        ),
                                    ],
                                    spacing=2,
                                    expand=True,
                                ),
                                ft.Column(
                                    controls=[
                                        ft.IconButton(
                                            ft.Icons.EDIT,
                                            tooltip="Editar valor da consulta",
                                            icon_color=ft.Colors.BLUE_600,
                                            on_click=lambda e, appointment_id=consulta_id, patient_name=nome, amount=valor: abrir_edicao_valor(
                                                appointment_id,
                                                patient_name,
                                                amount,
                                            ),
                                        ),
                                    ],
                                    spacing=0,
                                    horizontal_alignment=ft.CrossAxisAlignment.CENTER,
                                ),
                            ],
                            alignment=ft.MainAxisAlignment.SPACE_BETWEEN,
                            vertical_alignment=ft.CrossAxisAlignment.CENTER,
                        ),
                    )
                )

        calendar_view.content = renderizar_calendario()
        page.update()

    def renderizar_calendario():
        dias_da_semana = ["Dom", "Seg", "Ter", "Qua", "Qui", "Sex", "Sáb"]
        cabecalho = ft.Row(
            controls=[
                ft.Text(
                    f"{calendar.month_name[mes_atual]} {ano_atual}",
                    size=18 if tela_pequena else 22,
                    weight=ft.FontWeight.BOLD,
                    color=ft.Colors.GREEN_900,
                ),
            ],
            alignment=ft.MainAxisAlignment.SPACE_BETWEEN,
        )
        dias_header = ft.Row(
            controls=[
                ft.Container(
                    expand=True,
                    content=ft.Text(d, size=13, weight=ft.FontWeight.BOLD, color=ft.Colors.GREY_700),
                    alignment=ft.Alignment.CENTER,
                )
                for d in dias_da_semana
            ],
            spacing=2 if tela_pequena else 8,
        )

        rows = []
        for inicio in range(0, len(calendario_dias), 7):
            semana = calendario_dias[inicio:inicio + 7]
            cells = []
            for item in semana:
                if item.get("day") == 0:
                    container = ft.Container(
                        expand=True,
                        height=78 if tela_pequena else 110,
                        bgcolor=ft.Colors.GREY_50,
                        border_radius=12,
                    )
                    cells.append(container)
                    continue

                data = item["date"]
                qtd = item.get("appointment_count", 0)
                consultas_do_dia = item.get("appointments", [])[:3]

                def cor_por_status(status):
                    status_texto = str(status or "").strip().lower()
                    if status_texto == "confirmada":
                        return ft.Colors.GREEN_600
                    if status_texto == "cancelada":
                        return ft.Colors.RED_600
                    if status_texto == "pendente":
                        return ft.Colors.ORANGE_600
                    return ft.Colors.BLUE_700

                content_controls = [
                    ft.Text(
                        str(data.day),
                        size=13 if tela_pequena else 15,
                        weight=ft.FontWeight.BOLD,
                        color=ft.Colors.GREEN_900,
                    ),
                ]
                if qtd:
                    content_controls.append(
                        ft.Text(
                            f"{qtd} ag",
                            size=9 if tela_pequena else 11,
                            color=ft.Colors.BLUE_700,
                            max_lines=1,
                        )
                    )
                    if consultas_do_dia:
                        content_controls.append(
                            ft.Column(
                                controls=[
                                    ft.Text(
                                        nome,
                                        size=8 if tela_pequena else 9,
                                        color=cor_por_status(status),
                                        style=ft.TextStyle(
                                            decoration=(
                                                ft.TextDecoration.LINE_THROUGH
                                                if str(status or "").strip().lower() == "cancelada"
                                                else None
                                            )
                                        ),
                                        max_lines=1,
                                        overflow=ft.TextOverflow.ELLIPSIS,
                                    )
                                    for _, _, status, nome, _, _ in consultas_do_dia
                                ],
                                spacing=1,
                                alignment=ft.MainAxisAlignment.START,
                            )
                        )
                else:
                    content_controls.append(ft.Container(height=0))

                container = ft.Container(
                    expand=True,
                    height=78 if tela_pequena else 110,
                    padding=3 if tela_pequena else 8,
                    bgcolor=ft.Colors.WHITE if item["is_current_month"] else ft.Colors.GREY_50,
                    border_radius=12,
                    border=ft.Border.all(1, ft.Colors.GREY_200),
                    content=ft.Column(
                        controls=content_controls,
                        alignment=ft.MainAxisAlignment.START,
                        spacing=2,
                    ),
                    on_click=lambda e, d=data: abrir_modal(d),
                    ink=True,
                )
                if item["is_today"]:
                    container.bgcolor = ft.Colors.BLUE_50
                    container.border = ft.Border.all(1, ft.Colors.BLUE_300)
                cells.append(container)
            rows.append(
                ft.Row(
                    controls=cells,
                    spacing=2 if tela_pequena else 8,
                    vertical_alignment=ft.CrossAxisAlignment.START,
                )
            )

        return ft.Column(
            controls=[cabecalho, dias_header, *rows],
            spacing=12,
        )

    def mudar_mes(delta):
        nonlocal ano_atual, mes_atual
        novo_mes = mes_atual + delta
        novo_ano = ano_atual
        while novo_mes < 1:
            novo_mes += 12
            novo_ano -= 1
        while novo_mes > 12:
            novo_mes -= 12
            novo_ano += 1
        ano_atual, mes_atual = novo_ano, novo_mes
        carregar_consultas()

    def atualizar_status_consultas(e=None):
        try:
            carregar_consultas()
        except sqlite3.Error as erro:
            status_operacao.value = f"Não foi possível atualizar os status: {erro}"
            status_operacao.color = ft.Colors.RED_700
            status_operacao.visible = True
            page.update()
            return

        status_operacao.value = "Status das consultas do mês atualizados."
        status_operacao.color = ft.Colors.GREEN_700
        status_operacao.visible = True
        page.update()

    btn_atualizar = ft.Button(
        "Atualizar status",
        icon=ft.Icons.REFRESH,
        on_click=atualizar_status_consultas,
        style=ft.ButtonStyle(
            bgcolor=ft.Colors.GREEN_600,
            color=ft.Colors.WHITE,
            shape=ft.RoundedRectangleBorder(radius=10),
        ),
    )
    btn_mes_anterior = ft.IconButton(ft.Icons.CHEVRON_LEFT, on_click=lambda e: mudar_mes(-1))
    btn_mes_seguinte = ft.IconButton(ft.Icons.CHEVRON_RIGHT, on_click=lambda e: mudar_mes(1))

    modal_content = ft.Column(
        controls=[
            ft.Row(
                [
                    ft.Column(
                        controls=[
                            ft.Text("Agendar consulta", size=20, weight=ft.FontWeight.BOLD, color=ft.Colors.GREEN_900),
                            ft.Text("Preencha os detalhes da consulta abaixo.", size=13, color=ft.Colors.GREY_700),
                        ],
                        spacing=2,
                    ),
                    ft.IconButton(ft.Icons.CLOSE, on_click=fechar_modal),
                ],
                alignment=ft.MainAxisAlignment.SPACE_BETWEEN,
                vertical_alignment=ft.CrossAxisAlignment.START,
            ),
            ft.Container(
                padding=14,
                bgcolor=ft.Colors.GREEN,
                border_radius=14,
                content=selected_date_text,
            ),
            ft.Container(
                padding=16,
                bgcolor=ft.Colors.GREY_50,
                border_radius=16,
                content=ft.Column(
                    controls=[
                        ft.Text("Dados da consulta", size=15, weight=ft.FontWeight.BOLD, color=ft.Colors.GREY_800),
                        ft.ResponsiveRow(
                            controls=[
                                ft.Container(content=paciente_dropdown, col={"xs": 12, "sm": 8}),
                                ft.Container(content=horario_field, col={"xs": 12, "sm": 4}),
                            ],
                            spacing=10,
                            run_spacing=4,
                        ),
                        ft.Container(content=valor_field),
                        ft.Container(expand=True, content=status_dropdown),
                        form_status,
                    ],
                    spacing=12,
                ),
            ),
            ft.ResponsiveRow(
                controls=[
                    ft.Container(
                        content=ft.OutlinedButton("Cancelar", on_click=fechar_modal),
                        col={"xs": 12, "sm": 6},
                    ),
                    ft.Container(
                        content=ft.Button("Salvar consulta", icon=ft.Icons.SAVE, on_click=salvar_consulta),
                        col={"xs": 12, "sm": 6},
                    ),
                ],
                spacing=10,
                run_spacing=8,
            ),
        ],
        spacing=12,
    )
    modal_layer.content.content = modal_content

    top_bar = ft.Container(
        padding=12 if tela_pequena else 20,
        content=ft.Column(
            controls=[
                ft.Column(
                    controls=[
                        ft.Text(
                            "Agendamentos",
                            size=23 if tela_pequena else 28,
                            weight=ft.FontWeight.BOLD,
                        ),
                        ft.Text(
                            "Selecione um dia para agendar uma consulta",
                            color=ft.Colors.GREY_700,
                        ),
                    ],
                    spacing=2,
                ),
                ft.Row(
                    [btn_mes_anterior, btn_mes_seguinte, btn_atualizar],
                    spacing=6,
                    alignment=ft.MainAxisAlignment.END,
                ),
            ],
            spacing=8,
        ),
    )

    content = ft.Container(
        expand=True,
        padding=8 if tela_pequena else 10,
        content=ft.Column(
            expand=True,
            scroll=ft.ScrollMode.AUTO,
            controls=[
                top_bar,
                ft.Container(
                    padding=12 if tela_pequena else 24,
                    bgcolor=ft.Colors.WHITE,
                    border_radius=20,
                    border=ft.Border.all(1, ft.Colors.GREY_200),
                    shadow=ft.BoxShadow(blur_radius=12, color=ft.Colors.GREY_200, offset=ft.Offset(0, 3), spread_radius=0),
                    content=ft.ResponsiveRow(
                        controls=[
                            ft.Container(
                                content=calendar_view,
                                col={"xs": 12, "lg": 8, "xl": 9},
                            ),
                            ft.Container(
                                padding=12 if tela_pequena else 16,
                                bgcolor=ft.Colors.GREY_50,
                                border_radius=16,
                                content=ft.Column(
                                    controls=[
                                        ft.Text("Consultas do mês", size=18, weight=ft.FontWeight.BOLD),
                                        status_operacao,
                                        lista_consultas,
                                    ],
                                    spacing=12,
                                ),
                                col={"xs": 12, "lg": 4, "xl": 3},
                            ),
                        ],
                        spacing=20,
                        run_spacing=20,
                    ),
                ),
            ],
            spacing=20,
        ),
    )

    carregar_consultas()
    return ft.Stack(expand=True, controls=[content, modal_layer])
