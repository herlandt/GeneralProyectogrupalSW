"""Tests de los endpoints de salud (liveness y readiness)."""

from httpx import AsyncClient


async def test_health(client: AsyncClient) -> None:
    response = await client.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


async def test_ready_reports_db_status(client: AsyncClient) -> None:
    response = await client.get("/ready")
    # 200 si Postgres está arriba; 503 si no. En ambos casos el endpoint responde.
    assert response.status_code in (200, 503)
    assert "status" in response.json()


async def test_openapi_se_genera_con_errores_documentados(client: AsyncClient) -> None:
    # DX-2/DX-5: en desarrollo el esquema se genera (sin romper) y documenta los errores
    # comunes (p. ej. 402) en las operaciones bajo /api/v1.
    response = await client.get("/openapi.json")
    assert response.status_code == 200
    schema = response.json()
    operacion = schema["paths"]["/api/v1/pagos/historial"]["get"]["responses"]
    assert "402" in operacion  # error de dominio documentado por el responses común
