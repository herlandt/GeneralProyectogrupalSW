"""Esquemas transversales de la API."""

from pydantic import BaseModel


class ErrorResponse(BaseModel):
    """Forma uniforme de las respuestas de error del dominio (401/402/403/404/409).

    Coincide con lo que devuelven los exception handlers (`{"detail": "..."}`), para que
    la documentación OpenAPI describa con precisión los errores de cada operación (DX-2).
    """

    detail: str
