"""Adaptador de correo sobre Amazon SES (producción).

Implementa el mismo puerto que `ConsoleEmail` (`EmailPort`): se selecciona con
`settings.email_backend == "ses"`. `send_email` de boto3 es SÍNCRONO → se ejecuta
en un hilo para no bloquear el event loop.
"""

from __future__ import annotations

import anyio

from app.core.config import settings
from app.integrations.aws.session import get_aws_client


class SesEmail:
    def __init__(self) -> None:
        if not settings.ses_sender_email:
            raise ValueError("SES_SENDER_EMAIL debe configurarse cuando EMAIL_BACKEND='ses'.")
        self._sender: str = settings.ses_sender_email

    async def send(self, *, to: str, subject: str, body: str) -> None:
        await anyio.to_thread.run_sync(self._send, to, subject, body)

    def _send(self, to: str, subject: str, body: str) -> None:
        ses = get_aws_client("ses")
        ses.send_email(
            Source=self._sender,
            Destination={"ToAddresses": [to]},
            Message={
                "Subject": {"Data": subject, "Charset": "UTF-8"},
                "Body": {"Text": {"Data": body, "Charset": "UTF-8"}},
            },
        )
