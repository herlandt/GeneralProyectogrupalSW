"""Tests de la rúbrica: consejos accionables (qué reforzar, en escala entendible)."""

from app.ml import rubrica


def test_consejo_omite_indicador_que_ya_cumple_objetivo() -> None:
    # 0.857 ya es >= 0.85 (objetivo ALTO): NO se debe recomendar "subir" lo ya logrado.
    assert rubrica.consejo("documento", "coherencia_objetivos_resultados", 0.857) is None


def test_consejo_indicador_0_1_se_muestra_sobre_100_sin_decimales() -> None:
    # densidad_referencias: objetivo ALTO = 0.80; valor 0.586 -> debe verse 59 sobre 100.
    frase = rubrica.consejo("documento", "densidad_referencias", 0.586)
    assert frase is not None
    assert "sube" in frase
    assert "59" in frase and "80" in frase and "sobre 100" in frase
    assert "0." not in frase  # nunca en decimal (0.586 / 0.80)


def test_consejo_indicador_con_unidad_fisica_conserva_su_unidad() -> None:
    # ritmo (palabras/min, rango 60-200): NO es una nota /100, se muestra en su unidad.
    frase = rubrica.consejo("defensa", "ritmo_ppm", 110.0)
    assert frase is not None
    assert "110" in frase and "138" in frase
    assert "sobre 100" not in frase


def test_consejo_direccion_negativa_usa_reduce() -> None:
    # muletillas (menor = mejor): objetivo <= 2.5. Con 9/min hay que reducir.
    frase = rubrica.consejo("defensa", "muletillas_por_min", 9.0)
    assert frase is not None and frase.startswith("reduce")
    # Ya bajo el objetivo -> nada que reforzar.
    assert rubrica.consejo("defensa", "muletillas_por_min", 2.0) is None


def test_consejos_filtra_los_satisfechos() -> None:
    valores = {
        "densidad_referencias": 0.586,  # < 0.80 -> aparece
        "coherencia_objetivos_resultados": 0.857,  # >= 0.85 -> se omite
        "cohesion_secciones": 0.821,  # < 0.83 -> aparece
    }
    res = rubrica.consejos("documento", list(valores), valores)
    assert len(res) == 2
    assert not any("objetivos y resultados" in c for c in res)
    assert all("0." not in c for c in res)  # todo en escala 0-100, sin decimales 0.xx
