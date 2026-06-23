"""Paginación OPCIONAL y retrocompatible para listados (DX-1).

`limit`/`offset` son opcionales: si no se envían, el endpoint devuelve la lista completa
(comportamiento previo intacto) y la respuesta sigue siendo un array JSON (sin envelope),
para no romper a los clientes existentes. Cuando se envía `limit`, se acota el resultado.
"""

from dataclasses import dataclass
from typing import Annotated

from fastapi import Depends, Query

MAX_LIMIT = 200


@dataclass(frozen=True)
class Pagination:
    limit: int | None
    offset: int


def get_pagination(
    limit: Annotated[int | None, Query(ge=1, le=MAX_LIMIT)] = None,
    offset: Annotated[int, Query(ge=0)] = 0,
) -> Pagination:
    return Pagination(limit=limit, offset=offset)


PaginationDep = Annotated[Pagination, Depends(get_pagination)]
