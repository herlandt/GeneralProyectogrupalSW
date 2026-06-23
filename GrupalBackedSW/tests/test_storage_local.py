"""Tests del adaptador de almacenamiento local (SEG-1: contención de rutas)."""

from pathlib import Path

import pytest

from app.core.config import settings
from app.integrations.storage.local import LocalStorage


async def test_guarda_dentro_de_media(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(settings, "local_media_dir", str(tmp_path))
    url = await LocalStorage().save(
        key="documentos/1/v1/abc.pdf", data=b"%PDF-1.4", content_type="application/pdf"
    )
    assert url == "/media/documentos/1/v1/abc.pdf"
    assert (tmp_path / "documentos/1/v1/abc.pdf").read_bytes() == b"%PDF-1.4"


async def test_rechaza_path_traversal(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(settings, "local_media_dir", str(tmp_path))
    with pytest.raises(ValueError):
        await LocalStorage().save(
            key="../../../evil.txt", data=b"x", content_type="text/plain"
        )
    # No debe haberse escrito nada fuera del directorio de media.
    assert not (tmp_path.parent / "evil.txt").exists()
