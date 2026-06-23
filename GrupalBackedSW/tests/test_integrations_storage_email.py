"""Tests de los adaptadores de producción S3/SES y de la selección por la factory.

No tocan AWS: se inyecta un cliente boto3 falso que registra las llamadas.
"""

from typing import Any

import pytest

import app.integrations.email.ses as ses_mod
import app.integrations.storage.s3 as s3_mod
from app.core.config import settings
from app.integrations import factory


class _FakeAwsClient:
    def __init__(self) -> None:
        self.calls: list[tuple[str, dict[str, Any]]] = []

    def put_object(self, **kw: Any) -> dict[str, Any]:
        self.calls.append(("put_object", kw))
        return {}

    def send_email(self, **kw: Any) -> dict[str, Any]:
        self.calls.append(("send_email", kw))
        return {"MessageId": "fake"}


async def test_s3_storage_save_sube_y_devuelve_url(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(settings, "s3_documents_bucket", "mi-bucket")
    monkeypatch.setattr(settings, "aws_region", "us-east-1")
    fake = _FakeAwsClient()
    monkeypatch.setattr(s3_mod, "get_aws_client", lambda _svc: fake)

    url = await s3_mod.S3Storage().save(
        key="documentos/1/v1/x.pdf", data=b"%PDF-1.4", content_type="application/pdf"
    )
    assert url == "https://mi-bucket.s3.us-east-1.amazonaws.com/documentos/1/v1/x.pdf"
    metodo, kw = fake.calls[0]
    assert metodo == "put_object"
    assert kw["Bucket"] == "mi-bucket"
    assert kw["Key"] == "documentos/1/v1/x.pdf"
    assert kw["Body"] == b"%PDF-1.4"
    assert kw["ContentType"] == "application/pdf"


def test_s3_storage_requiere_bucket(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(settings, "s3_documents_bucket", None)
    with pytest.raises(ValueError):
        s3_mod.S3Storage()


async def test_ses_email_send_invoca_a_ses(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(settings, "ses_sender_email", "no-reply@tesisguard.test")
    fake = _FakeAwsClient()
    monkeypatch.setattr(ses_mod, "get_aws_client", lambda _svc: fake)

    await ses_mod.SesEmail().send(to="user@x.com", subject="Hola", body="Cuerpo")
    metodo, kw = fake.calls[0]
    assert metodo == "send_email"
    assert kw["Source"] == "no-reply@tesisguard.test"
    assert kw["Destination"]["ToAddresses"] == ["user@x.com"]
    assert kw["Message"]["Subject"]["Data"] == "Hola"


def test_ses_email_requiere_sender(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(settings, "ses_sender_email", None)
    with pytest.raises(ValueError):
        ses_mod.SesEmail()


def test_factory_honra_backend_configurado(monkeypatch: pytest.MonkeyPatch) -> None:
    # Por defecto: local + console.
    factory.get_storage_port.cache_clear()
    factory.get_email_port.cache_clear()
    from app.integrations.email.console import ConsoleEmail
    from app.integrations.storage.local import LocalStorage

    assert isinstance(factory.get_storage_port(), LocalStorage)
    assert isinstance(factory.get_email_port(), ConsoleEmail)

    # Configurado a s3/ses: la factory devuelve los adaptadores de producción.
    monkeypatch.setattr(settings, "storage_backend", "s3")
    monkeypatch.setattr(settings, "s3_documents_bucket", "b")
    monkeypatch.setattr(settings, "email_backend", "ses")
    monkeypatch.setattr(settings, "ses_sender_email", "s@x.com")
    factory.get_storage_port.cache_clear()
    factory.get_email_port.cache_clear()
    try:
        assert isinstance(factory.get_storage_port(), s3_mod.S3Storage)
        assert isinstance(factory.get_email_port(), ses_mod.SesEmail)
    finally:
        # Restaura el caché para no contaminar otros tests.
        factory.get_storage_port.cache_clear()
        factory.get_email_port.cache_clear()
