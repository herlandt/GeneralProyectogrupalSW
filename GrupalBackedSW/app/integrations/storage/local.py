"""Adaptador de almacenamiento para desarrollo: guarda en disco local.

Los archivos se sirven en `/media/...` (ver StaticFiles en app/main.py).
"""

from pathlib import Path

from app.core.config import settings


class LocalStorage:
    async def save(self, *, key: str, data: bytes, content_type: str) -> str:
        base = Path(settings.local_media_dir).resolve()
        destino = (base / key).resolve()
        # Defensa en profundidad contra path traversal: la ruta final debe quedar
        # contenida en el directorio de media (aunque la `key` ya se genera sin el
        # nombre del cliente). Evita que un `..` en la key escriba fuera de media.
        if not destino.is_relative_to(base):
            raise ValueError("Ruta de almacenamiento fuera del directorio permitido")
        destino.parent.mkdir(parents=True, exist_ok=True)
        destino.write_bytes(data)
        return f"/media/{key}"
