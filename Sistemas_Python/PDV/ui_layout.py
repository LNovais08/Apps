import flet as ft


def responsive_table(page: ft.Page, table: ft.DataTable, min_width: int) -> ft.Row:
    table.width = min_width

    def resize(event: ft.LayoutSizeChangeEvent) -> None:
        if event.width <= 0:
            return
        width = max(min_width, event.width)
        if table.width != width:
            table.width = width
            page.update()

    return ft.Row([table], scroll=ft.ScrollMode.AUTO, on_size_change=resize)
