"""Tests del submódulo Usuarios (CU-01): registro, login, perfil y reset."""

import io
from collections.abc import Iterator

import pytest
from httpx import AsyncClient

from app.integrations.factory import get_storage_port
from app.main import app
from tests.conftest import FakeEmail

REGISTRO = {"nombre": "Ana López", "email": "ana@example.com", "password": "secret123"}

# PNG mínimo válido (firma + relleno) para las pruebas de subida de foto.
_PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 64


class _FakeStorage:
    async def save(self, *, key: str, data: bytes, content_type: str) -> str:
        return f"/media/{key}"


@pytest.fixture
def storage_fake() -> Iterator[None]:
    app.dependency_overrides[get_storage_port] = lambda: _FakeStorage()
    yield
    app.dependency_overrides.pop(get_storage_port, None)


async def test_register_login_me(client: AsyncClient) -> None:
    r = await client.post("/api/v1/auth/register", json=REGISTRO)
    assert r.status_code == 201
    assert r.json()["email"] == "ana@example.com"
    assert r.json()["rol"] == "ESTUDIANTE"

    r = await client.post(
        "/api/v1/auth/login",
        data={"username": REGISTRO["email"], "password": REGISTRO["password"]},
    )
    assert r.status_code == 200
    token = r.json()["access_token"]

    r = await client.get("/api/v1/usuarios/me", headers={"Authorization": f"Bearer {token}"})
    assert r.status_code == 200
    assert r.json()["email"] == "ana@example.com"


async def test_register_email_duplicado(client: AsyncClient) -> None:
    await client.post("/api/v1/auth/register", json=REGISTRO)
    r = await client.post("/api/v1/auth/register", json=REGISTRO)
    assert r.status_code == 409


async def test_login_credenciales_invalidas(client: AsyncClient) -> None:
    await client.post("/api/v1/auth/register", json=REGISTRO)
    r = await client.post(
        "/api/v1/auth/login", data={"username": REGISTRO["email"], "password": "incorrecta"}
    )
    # CU-01: credenciales inválidas -> 401 (autenticación), no 409.
    assert r.status_code == 401
    assert r.headers.get("WWW-Authenticate") == "Bearer"


async def _registrar_y_token(client: AsyncClient) -> str:
    await client.post("/api/v1/auth/register", json=REGISTRO)
    r = await client.post(
        "/api/v1/auth/login",
        data={"username": REGISTRO["email"], "password": REGISTRO["password"]},
    )
    return str(r.json()["access_token"])


async def test_logout_cu01(client: AsyncClient) -> None:
    token = await _registrar_y_token(client)
    r = await client.post("/api/v1/auth/logout", headers={"Authorization": f"Bearer {token}"})
    assert r.status_code == 200
    # Requiere sesión: sin token, 401.
    assert (await client.post("/api/v1/auth/logout")).status_code == 401


async def test_editar_preferencias_cu01(client: AsyncClient) -> None:
    token = await _registrar_y_token(client)
    cab = {"Authorization": f"Bearer {token}"}
    r = await client.patch(
        "/api/v1/usuarios/me",
        json={"preferencias": {"tema": "oscuro", "idioma": "es"}},
        headers=cab,
    )
    assert r.status_code == 200
    assert r.json()["preferencias"] == {"tema": "oscuro", "idioma": "es"}
    # Persisten al releer el perfil.
    r = await client.get("/api/v1/usuarios/me", headers=cab)
    assert r.json()["preferencias"]["tema"] == "oscuro"


async def test_me_requiere_autenticacion(client: AsyncClient) -> None:
    r = await client.get("/api/v1/usuarios/me")
    assert r.status_code == 401


async def test_token_sub_no_numerico_da_401(client: AsyncClient) -> None:
    # SEG-5: un JWT válido pero con `sub` no numérico debe dar 401, no un 500 por int().
    from app.core.security import create_access_token

    token = create_access_token("no-numerico")
    r = await client.get("/api/v1/usuarios/me", headers={"Authorization": f"Bearer {token}"})
    assert r.status_code == 401


async def test_subir_foto_valida(client: AsyncClient, storage_fake: None) -> None:
    token = await _registrar_y_token(client)
    r = await client.post(
        "/api/v1/usuarios/me/foto",
        files={"file": ("yo.png", io.BytesIO(_PNG), "image/png")},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert r.status_code == 200, r.text
    url = r.json()["foto_perfil_url"]
    assert url.endswith(".png")
    assert ".." not in url


async def test_subir_foto_no_es_imagen_rechazada(client: AsyncClient, storage_fake: None) -> None:
    # SEG-2: content-type dice imagen, pero el contenido no lo es -> 409 (magic bytes).
    token = await _registrar_y_token(client)
    r = await client.post(
        "/api/v1/usuarios/me/foto",
        files={"file": ("x.png", io.BytesIO(b"esto no es una imagen"), "image/png")},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert r.status_code == 409, r.text


async def test_subir_foto_tipo_no_permitido_rechazada(
    client: AsyncClient, storage_fake: None
) -> None:
    token = await _registrar_y_token(client)
    r = await client.post(
        "/api/v1/usuarios/me/foto",
        files={"file": ("doc.txt", io.BytesIO(b"texto"), "text/plain")},
        headers={"Authorization": f"Bearer {token}"},
    )
    assert r.status_code == 409, r.text


async def test_password_reset_flow(client: AsyncClient, fake_email: FakeEmail) -> None:
    await client.post("/api/v1/auth/register", json=REGISTRO)

    r = await client.post("/api/v1/auth/password-reset/request", json={"email": REGISTRO["email"]})
    assert r.status_code == 202
    assert len(fake_email.messages) == 1

    token = fake_email.messages[-1]["body"].split("token=")[-1].strip()
    r = await client.post(
        "/api/v1/auth/password-reset/confirm",
        json={"token": token, "new_password": "nuevaclave123"},
    )
    assert r.status_code == 200

    r = await client.post(
        "/api/v1/auth/login",
        data={"username": REGISTRO["email"], "password": "nuevaclave123"},
    )
    assert r.status_code == 200
