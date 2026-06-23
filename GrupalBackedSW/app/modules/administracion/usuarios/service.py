"""Lógica de negocio del submódulo Usuarios (CU-01)."""

import hashlib
import secrets
from datetime import timedelta
from uuid import uuid4

from sqlalchemy.ext.asyncio import AsyncSession

from app.core.audit.service import AuditService
from app.core.config import settings
from app.core.enums import RolUsuario
from app.core.exceptions import AuthenticationError, BusinessRuleError
from app.core.security import create_access_token, hash_password, verify_password
from app.core.time import now_naive_utc as _now
from app.integrations.email.port import EmailPort
from app.integrations.storage.port import StoragePort
from app.modules.administracion.usuarios.models import TokenResetPassword, Usuario
from app.modules.administracion.usuarios.repository import (
    TokenResetRepository,
    UsuarioRepository,
)
from app.modules.administracion.usuarios.schemas import (
    PasswordResetConfirm,
    UsuarioRegister,
    UsuarioUpdate,
)

# Foto de perfil: solo imágenes, validadas por content-type Y por magic bytes (no se
# confía en lo que declara el cliente), con tope de tamaño. (SEG-2)
MAX_FOTO_BYTES = 5 * 1024 * 1024  # 5 MB
_IMAGEN_EXT: dict[str, str] = {
    "image/png": ".png",
    "image/jpeg": ".jpg",
    "image/webp": ".webp",
}


def _validar_imagen(content: bytes, content_type: str) -> str:
    """Valida que el contenido sea una imagen permitida; devuelve la extensión segura."""
    if content_type not in _IMAGEN_EXT:
        raise BusinessRuleError("Formato de imagen no soportado: usa PNG, JPG o WEBP")
    if not content:
        raise BusinessRuleError("El archivo está vacío")
    if len(content) > MAX_FOTO_BYTES:
        raise BusinessRuleError("La imagen supera el tamaño máximo permitido (5 MB)")
    es_png = content.startswith(b"\x89PNG\r\n\x1a\n")
    es_jpeg = content.startswith(b"\xff\xd8\xff")
    es_webp = content[:4] == b"RIFF" and content[8:12] == b"WEBP"
    if not (es_png or es_jpeg or es_webp):
        raise BusinessRuleError("El contenido del archivo no es una imagen válida")
    return _IMAGEN_EXT[content_type]


class UsuarioService:
    def __init__(self, db: AsyncSession, email: EmailPort, storage: StoragePort) -> None:
        self.db = db
        self.users = UsuarioRepository(db)
        self.tokens = TokenResetRepository(db)
        self.audit = AuditService(db)
        self.email = email
        self.storage = storage

    async def register(self, data: UsuarioRegister) -> Usuario:
        if await self.users.get_by_email(data.email):
            raise BusinessRuleError("Ya existe una cuenta con ese correo")
        user = Usuario(
            nombre=data.nombre,
            email=data.email,
            password_hash=hash_password(data.password),
            rol=RolUsuario.ESTUDIANTE,
        )
        await self.users.add(user)
        await self.audit.log(
            actor_id=user.id, accion="USER_REGISTERED", entidad="usuario", entidad_id=user.id
        )
        return user

    async def authenticate(self, email: str, password: str) -> str:
        user = await self.users.get_by_email(email)
        if user is None or not user.activo or not verify_password(password, user.password_hash):
            # CU-01: fallo de autenticación -> 401 (no 409).
            raise AuthenticationError("Credenciales inválidas")
        await self.audit.log(
            actor_id=user.id, accion="USER_LOGIN", entidad="usuario", entidad_id=user.id
        )
        return create_access_token(str(user.id))

    async def logout(self, user: Usuario) -> None:
        """CU-01: cierre de sesión. Con JWT stateless el token se descarta en el cliente;
        aquí se registra el evento en la bitácora (postcondición del CU)."""
        await self.audit.log(
            actor_id=user.id, accion="USER_LOGOUT", entidad="usuario", entidad_id=user.id
        )

    async def update_profile(self, user: Usuario, data: UsuarioUpdate) -> Usuario:
        if data.nombre is not None:
            user.nombre = data.nombre
        if data.preferencias is not None:
            user.preferencias = data.preferencias
        await self.db.flush()
        await self.audit.log(
            actor_id=user.id, accion="PROFILE_UPDATED", entidad="usuario", entidad_id=user.id
        )
        return user

    async def set_foto(
        self, user: Usuario, filename: str, content: bytes, content_type: str
    ) -> Usuario:
        # Se valida el contenido y se ignora el filename del cliente para la ruta (SEG-1/SEG-2).
        ext = _validar_imagen(content, content_type)
        key = f"usuarios/{user.id}/{uuid4().hex}{ext}"
        user.foto_perfil_url = await self.storage.save(
            key=key, data=content, content_type=content_type
        )
        await self.db.flush()
        # CU-01 (postcondición): el cambio de foto también es una actualización de cuenta.
        await self.audit.log(
            actor_id=user.id,
            accion="PROFILE_PHOTO_UPDATED",
            entidad="usuario",
            entidad_id=user.id,
        )
        return user

    async def request_reset(self, email: str) -> None:
        user = await self.users.get_by_email(email)
        if user is None:
            return  # no se revela si el correo existe
        raw = secrets.token_urlsafe(32)
        token = TokenResetPassword(
            usuario_id=user.id,
            token_hash=hashlib.sha256(raw.encode()).hexdigest(),
            expires_at=_now() + timedelta(minutes=settings.password_reset_expire_minutes),
        )
        await self.tokens.add(token)
        link = f"{settings.frontend_base_url}/reset?token={raw}"
        await self.email.send(
            to=email,
            subject="Restablecer contraseña — TesisGuard",
            body=f"Para restablecer tu contraseña abre este enlace:\n{link}",
        )
        await self.audit.log(
            actor_id=user.id,
            accion="PASSWORD_RESET_REQUESTED",
            entidad="usuario",
            entidad_id=user.id,
        )

    async def confirm_reset(self, data: PasswordResetConfirm) -> None:
        token_hash = hashlib.sha256(data.token.encode()).hexdigest()
        token = await self.tokens.get_by_hash(token_hash)
        if token is None or token.used_at is not None or token.expires_at < _now():
            raise BusinessRuleError("Token inválido o expirado")
        user = await self.users.get_or_404(token.usuario_id)
        user.password_hash = hash_password(data.new_password)
        token.used_at = _now()
        await self.db.flush()
        await self.audit.log(
            actor_id=user.id,
            accion="PASSWORD_RESET_COMPLETED",
            entidad="usuario",
            entidad_id=user.id,
        )
