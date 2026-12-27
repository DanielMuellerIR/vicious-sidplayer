"""Zeittexte der Engine und Darstellung älterer Snapshot- oder Verlaufsfelder."""

from math import isfinite
from .snapshot import Snapshot


def format_playtime(seconds: object) -> str:
    if not isinstance(seconds, (int, float)) or seconds < 0:
        return "0:00"
    if isinstance(seconds, float) and not isfinite(seconds):
        return "0:00"
    hours, rest = divmod(int(min(seconds, 360_000)), 3600)
    minutes, whole_seconds = divmod(rest, 60)
    return (
        f"{hours}:{minutes:02d}:{whole_seconds:02d}" if hours else f"{minutes}:{whole_seconds:02d}"
    )


def playtime_text(state: Snapshot, field: str) -> str:
    text = state.get(field + "Text")
    return text if isinstance(text, str) else format_playtime(state.get(field))
