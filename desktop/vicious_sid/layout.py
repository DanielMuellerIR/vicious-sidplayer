from PySide6.QtWidgets import QHBoxLayout, QWidget


def row_widget(
    spacing: int = 8, margins: tuple[int, int, int, int] = (0, 0, 0, 0)
) -> tuple[QWidget, QHBoxLayout]:
    widget = QWidget()
    layout = QHBoxLayout(widget)
    layout.setContentsMargins(*margins)
    layout.setSpacing(spacing)
    return widget, layout


def line() -> QWidget:
    widget = QWidget()
    widget.setFixedHeight(1)
    widget.setObjectName("separator")
    return widget
