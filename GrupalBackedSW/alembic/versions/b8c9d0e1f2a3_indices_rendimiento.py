"""índices de rendimiento en columnas filtradas (PERF-2)

Revision ID: b8c9d0e1f2a3
Revises: a7b8c9d0e1f2
Create Date: 2026-06-23 12:00:00.000000

Añade índices en columnas usadas en filtros/ordenamientos frecuentes:
- bitacora.created_at        (reportes: filtro por periodo + ORDER BY DESC)
- version_documento.estado_analisis (recuperación de análisis huérfanos al arranque)
- pago.estado               (dashboard / reportes de ganancias)
- suscripcion.estado        (consultas de suscripción activa)

Nota: en tablas grandes conviene crearlos con CREATE INDEX CONCURRENTLY (fuera de
transacción) para no bloquear escrituras; a la escala actual el índice normal es seguro.
"""

from collections.abc import Sequence

from alembic import op

revision: str = "b8c9d0e1f2a3"
down_revision: str | None = "a7b8c9d0e1f2"
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.create_index("ix_bitacora_created_at", "bitacora", ["created_at"])
    op.create_index(
        "ix_version_documento_estado_analisis", "version_documento", ["estado_analisis"]
    )
    op.create_index("ix_pago_estado", "pago", ["estado"])
    op.create_index("ix_suscripcion_estado", "suscripcion", ["estado"])


def downgrade() -> None:
    op.drop_index("ix_suscripcion_estado", table_name="suscripcion")
    op.drop_index("ix_pago_estado", table_name="pago")
    op.drop_index("ix_version_documento_estado_analisis", table_name="version_documento")
    op.drop_index("ix_bitacora_created_at", table_name="bitacora")
