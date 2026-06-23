# Imagen del backend FastAPI de TesisGuard.
# OJO: el contexto de build es ../GrupalBackedSW (ver docker-compose.yml).
FROM python:3.14-slim

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /app

# curl: solo para el healthcheck. psycopg[binary] ya trae sus binarios (no se compila nada).
RUN apt-get update \
    && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/*

# 1) Dependencias primero (capa cacheable: no se reinstala si solo cambia el código).
COPY requirements.txt ./
RUN pip install -r requirements.txt

# 2) Código de la app (incluye alembic/, alembic.ini y app/ml/models/*.pkl).
COPY . .

# Usuario no root + carpeta de subidas escribible (se monta como volumen para persistir).
RUN useradd --create-home appuser \
    && mkdir -p /app/media \
    && chown -R appuser /app
USER appuser

EXPOSE 8000

# Migra la BD y arranca. Notas:
#  --loop asyncio        -> psycopg async no usa uvloop; usamos el loop estándar.
#  --proxy-headers ...   -> respeta el esquema https/wss que reenvía Caddy.
CMD ["sh", "-c", "alembic upgrade head && exec uvicorn app.main:app --host 0.0.0.0 --port 8000 --loop asyncio --proxy-headers --forwarded-allow-ips='*'"]
