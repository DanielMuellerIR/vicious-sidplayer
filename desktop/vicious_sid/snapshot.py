"""Zustandsdeltas der Engine für die Qt-Ansichten zusammenführen."""

from collections.abc import Mapping
from types import MappingProxyType
from typing import Any

Snapshot = Mapping[str, Any]


def freeze(value: Any) -> Any:
    if isinstance(value, dict):
        return MappingProxyType({key: freeze(item) for key, item in value.items()})
    if isinstance(value, list):
        return tuple(freeze(item) for item in value)
    return value


def merge_snapshot(previous: Snapshot, delta: dict[str, Any]) -> Snapshot:
    # Unveränderte Dokumente bleiben über mehrere Snapshots geteilt und schreibgeschützt.
    state = dict(previous)
    state.update({key: freeze(value) for key, value in delta.items()})
    export = dict(state.get("export", {}))
    export["items"] = state.get("exportItems", ())
    export["selected"] = state.get("exportSelected", ())
    state["export"] = MappingProxyType(export)
    return MappingProxyType(state)
