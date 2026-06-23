# TesisGuard — Proyecto grupal (monorepo)

Repositorio consolidado del proyecto **TesisGuard**: agrupa el código del backend, el frontend web, la app móvil y la configuración de despliegue.

## Estructura

| Carpeta | Descripción | Stack |
|---|---|---|
| [`GrupalBackedSW/`](GrupalBackedSW/) | API / core orquestador + IA evaluadora propia | FastAPI · SQLAlchemy async · PostgreSQL · scikit-learn |
| [`GrupalFrontSW/`](GrupalFrontSW/) | Frontend web (admin + estudiante) | Angular · Tailwind |
| [`GrupalMobile/`](GrupalMobile/) | App móvil del estudiante | Flutter |
| [`deploy/`](deploy/) | Despliegue (EC2, Docker, Caddy, IAM) | Docker Compose · Caddy · AWS |

## Notas

- Este repo es un **snapshot consolidado** del código. Cada subproyecto tiene además su propio repositorio de trabajo.
- **No incluye secretos**: los archivos `.env` quedan fuera; usa los `*.env.example` como plantilla.
- Tampoco incluye dependencias ni artefactos de build (`.venv`, `node_modules`, `build/`), que se regeneran con los gestores de cada stack.

## Cómo levantar cada parte

- **Backend:** `cd GrupalBackedSW`, crear venv, `pip install -r requirements.txt`, configurar `.env` (ver `.env.example`), `python run.py`.
- **Frontend:** `cd GrupalFrontSW`, `npm install`, `npm start`.
- **Móvil:** `cd GrupalMobile`, `flutter pub get`, `flutter run`.
