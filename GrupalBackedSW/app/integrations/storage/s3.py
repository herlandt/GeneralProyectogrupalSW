"""Adaptador de almacenamiento sobre Amazon S3 (producción).

Implementa el mismo puerto que `LocalStorage` (`StoragePort`): se selecciona con
`settings.storage_backend == "s3"`. `put_object` de boto3 es SÍNCRONO → se ejecuta
en un hilo para no bloquear el event loop.
"""

from __future__ import annotations

import anyio

from app.core.config import settings
from app.integrations.aws.session import get_aws_client


class S3Storage:
    def __init__(self) -> None:
        if not settings.s3_documents_bucket:
            raise ValueError(
                "S3_DOCUMENTS_BUCKET debe configurarse cuando STORAGE_BACKEND='s3'."
            )
        self._bucket: str = settings.s3_documents_bucket

    async def save(self, *, key: str, data: bytes, content_type: str) -> str:
        await anyio.to_thread.run_sync(self._put, key, data, content_type)
        return f"https://{self._bucket}.s3.{settings.aws_region}.amazonaws.com/{key}"

    def _put(self, key: str, data: bytes, content_type: str) -> None:
        s3 = get_aws_client("s3")
        s3.put_object(Bucket=self._bucket, Key=key, Body=data, ContentType=content_type)
