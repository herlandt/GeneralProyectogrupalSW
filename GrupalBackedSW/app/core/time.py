"""Utilidades de tiempo compartidas."""

from datetime import UTC, datetime


def now_naive_utc() -> datetime:
    """Instante actual en UTC, sin zona (las columnas son TIMESTAMP naive)."""
    return datetime.now(UTC).replace(tzinfo=None)
