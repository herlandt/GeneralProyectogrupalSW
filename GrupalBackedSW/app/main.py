"""Punto de entrada de la aplicación. Solo arma (wiring) las piezas;
no contiene lógica de negocio.
"""

import logging
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles
from sqlalchemy import text

from app.core.config import settings
from app.core.database import engine
from app.core.exceptions import (
    AuthenticationError,
    BusinessRuleError,
    ResourceNotFoundError,
)
from app.core.schemas import ErrorResponse
from app.modules.administracion.router import router as administracion_router
from app.modules.auditoria_documental.auditoria.service import reiniciar_analisis_huerfanos
from app.modules.auditoria_documental.router import router as auditoria_documental_router
from app.modules.simulador.router import router as simulador_router

logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(_app: FastAPI) -> AsyncIterator[None]:
    """Recupera al arrancar los análisis que quedaron EN_PROCESO por un reinicio."""
    try:
        n = await reiniciar_analisis_huerfanos()
        if n:
            logger.info("Arranque: %d análisis huérfanos reiniciados a PENDIENTE", n)
    except Exception:
        logger.exception("Arranque: no se pudieron reiniciar los análisis huérfanos")
    yield


# DX-5: la documentación interactiva (Swagger/redoc/openapi.json) solo se expone en
# desarrollo; en producción queda deshabilitada (None) para no publicar el esquema interno.
app = FastAPI(
    title=settings.app_name,
    debug=settings.debug,
    lifespan=lifespan,
    docs_url="/docs" if settings.debug else None,
    redoc_url="/redoc" if settings.debug else None,
    openapi_url="/openapi.json" if settings.debug else None,
)

# DX-2: errores de dominio comunes, documentados para TODAS las operaciones en OpenAPI.
ERRORES_COMUNES: dict[int | str, dict[str, object]] = {
    401: {"model": ErrorResponse, "description": "No autenticado"},
    402: {"model": ErrorResponse, "description": "Requiere una suscripción activa"},
    403: {"model": ErrorResponse, "description": "Sin permiso para esta operación (rol)"},
    404: {"model": ErrorResponse, "description": "Recurso no encontrado"},
    409: {"model": ErrorResponse, "description": "Conflicto con una regla de negocio"},
}

# El frontend (web y móvil) vive en orígenes separados.
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Archivos subidos en desarrollo (storage local). En producción se sirven desde S3.
Path(settings.local_media_dir).mkdir(parents=True, exist_ok=True)
app.mount("/media", StaticFiles(directory=settings.local_media_dir), name="media")

# Traduce las excepciones del dominio a respuestas HTTP.
# Así los services se mantienen libres de detalles de HTTP.


@app.exception_handler(ResourceNotFoundError)
def handle_not_found(request: Request, exc: ResourceNotFoundError) -> JSONResponse:
    return JSONResponse(status_code=404, content={"detail": str(exc)})


@app.exception_handler(BusinessRuleError)
def handle_business_rule(request: Request, exc: BusinessRuleError) -> JSONResponse:
    return JSONResponse(status_code=409, content={"detail": str(exc)})


@app.exception_handler(AuthenticationError)
def handle_auth_error(request: Request, exc: AuthenticationError) -> JSONResponse:
    # CU-01: credenciales inválidas -> 401 (no 409), con el reto estándar de Bearer.
    return JSONResponse(
        status_code=401,
        content={"detail": str(exc)},
        headers={"WWW-Authenticate": "Bearer"},
    )


@app.exception_handler(Exception)
async def handle_unexpected(request: Request, exc: Exception) -> JSONResponse:
    # Cualquier error no controlado: se registra con traza en el log del servidor,
    # pero al cliente solo le llega un mensaje genérico (no se filtran detalles internos).
    logger.exception("Error no controlado en %s %s", request.method, request.url.path)
    return JSONResponse(status_code=500, content={"detail": "Error interno del servidor"})


@app.get("/health", tags=["health"])
def health() -> dict[str, str]:
    """Liveness: confirma que la app responde."""
    return {"status": "ok"}


@app.get("/ready", tags=["health"])
async def ready() -> JSONResponse:
    """Readiness: confirma que la app puede comunicarse con la base de datos."""
    try:
        async with engine.connect() as conn:
            await conn.execute(text("SELECT 1"))
    except Exception:
        return JSONResponse(status_code=503, content={"status": "db_unavailable"})
    return JSONResponse(status_code=200, content={"status": "ready"})


app.include_router(administracion_router, prefix="/api/v1", responses=ERRORES_COMUNES)
app.include_router(auditoria_documental_router, prefix="/api/v1", responses=ERRORES_COMUNES)
app.include_router(simulador_router, prefix="/api/v1", responses=ERRORES_COMUNES)
