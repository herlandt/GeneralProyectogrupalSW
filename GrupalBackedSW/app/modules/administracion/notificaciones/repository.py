"""Acceso a datos — notificaciones in-app (CU-02)."""

from collections.abc import Sequence

from sqlalchemy import select

from app.core.repository import BaseRepository
from app.modules.administracion.notificaciones.models import NotificacionUsuario


class NotificacionRepository(BaseRepository[NotificacionUsuario]):
    model = NotificacionUsuario

    async def por_usuario(
        self, usuario_id: int, *, limit: int | None = None, offset: int = 0
    ) -> Sequence[NotificacionUsuario]:
        stmt = (
            select(NotificacionUsuario)
            .where(NotificacionUsuario.usuario_id == usuario_id)
            .order_by(NotificacionUsuario.created_at.desc())
        )
        if limit is not None:  # DX-1: paginación opcional (sin limit -> lista completa)
            stmt = stmt.offset(offset).limit(limit)
        result = await self.db.execute(stmt)
        return result.scalars().all()
