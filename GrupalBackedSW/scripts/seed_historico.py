"""Seed de DATOS HISTÓRICOS para TesisGuard — SIN Gemini ni AWS.

Concentra TODO en UNA sola cuenta de estudiante (por defecto estudiante@tesisguard.com):
registra las tesis reales de `tesis/` como documentos/versiones de esa cuenta, las EVALÚA
con el modelo ML LOCAL (RandomForest en `app/ml`, leyendo el PDF y calculando las 6 features
localmente: 0 tokens de Gemini, 0 llamadas a AWS) y genera el histórico completo de esa
cuenta: suscripción + pagos, auditoría documental (nivel + observaciones + comparación entre
versiones), simulaciones con tribunal (preguntas/respuestas/evaluaciones), métricas
biométricas, resultado de la defensa, notificaciones y bitácora.

Todo el texto que normalmente produciría un LLM se inserta desde plantillas locales.

Uso (desde la raíz del backend o dentro del contenedor api):
    python -m scripts.seed_historico                       # cuenta estudiante@tesisguard.com
    python -m scripts.seed_historico --cuenta otra@x.com   # otra cuenta destino
    python -m scripts.seed_historico --limit 8             # solo las primeras 8 tesis
    python -m scripts.seed_historico --reset               # borra lo sembrado y vuelve a sembrar
    python -m scripts.seed_historico --sin-evaluacion-real # niveles sintéticos (no abre PDFs)

Idempotente: lo sembrado se reconoce por el prefijo de título de documento ("Tesis MTIC — "),
el prefijo de pago ("seed_") y, para el histórico previo, el dominio @seed.tesisguard.local.
`--reset` borra SOLO eso (no toca los documentos/sesiones reales de la cuenta).
"""

from __future__ import annotations

import argparse
import logging
import random
import re
import sys
import unicodedata
from datetime import datetime, timedelta
from decimal import Decimal
from pathlib import Path

from sqlalchemy import create_engine, delete, select
from sqlalchemy.orm import Session

from app.core.audit.models import Bitacora
from app.core.config import settings
from app.core.enums import (
    CategoriaObservacion,
    EstadoAlertaEtica,
    EstadoAnalisis,
    EstadoEticaTesis,
    EstadoPago,
    EstadoSesion,
    EstadoSuscripcion,
    FormatoDocumento,
    NivelDificultad,
    NivelPreparacion,
    RolUsuario,
)
from app.core.security import hash_password
from app.core.time import now_naive_utc
from app.integrations.analysis.extraction import extraer_texto
from app.integrations.analysis.features import DocumentoFeatures
from app.ml import predictor, rubrica
from app.modules.administracion.notificaciones.models import NotificacionUsuario
from app.modules.administracion.pagos.models import Pago
from app.modules.administracion.suscripciones.models import PlanSuscripcion, Suscripcion
from app.modules.administracion.usuarios.models import Usuario
from app.modules.auditoria_documental.auditoria.models import Observacion, ResultadoAuditoria
from app.modules.auditoria_documental.documentos.models import Documento, VersionDocumento
from app.modules.auditoria_documental.etica.models import AlertaEtica
from app.modules.simulador.biometrico.models import MetricaBiometrica
from app.modules.simulador.simulaciones.models import SesionSimulacion
from app.modules.simulador.tribunal.models import (
    EvaluacionRespuesta,
    PreguntaTribunal,
    RespuestaEstudiante,
    ResultadoSimulacion,
)

logging.basicConfig(level=logging.INFO, format="%(message)s")
log = logging.getLogger("seed")

CUENTA_DEFECTO = "estudiante@tesisguard.com"  # TODO el histórico cae aquí
PASSWORD = "Tesis1234"
DOC_PREFIX = "Tesis MTIC — "  # marcador para reconocer documentos sembrados
PAGO_PREFIX = "seed_"  # marcador para reconocer pagos sembrados
LEGACY_DOMAIN = "@seed.tesisguard.local"  # cuentas del seed anterior (1 por tesis)
ADMIN_EMAIL = "admin@seed.tesisguard.local"  # admin para resolver alertas de ética
RAIZ = Path(__file__).resolve().parents[1]
DIR_TESIS = RAIZ / "tesis" / "Maestría en Tecnologías de la Información y Comunicaciones"

# --- Contenido enlatado (lo que normalmente generaría el LLM) ------------------------------
PREGUNTAS_GENERICAS = (
    "¿Cuál es el problema de investigación que aborda tu tesis y por qué es relevante?",
    "¿Qué objetivos específicos planteaste y cómo verificaste su cumplimiento?",
    "Describe la metodología empleada y justifica por qué es la adecuada para tu problema.",
    "¿Cuáles son los principales resultados y cómo respaldan tus conclusiones?",
    "¿Qué limitaciones identificaste en tu estudio y cómo las mitigaste?",
    "¿En qué se diferencia tu propuesta de los trabajos previos del área?",
)
PREGUNTAS_TEMA = (
    "Profundiza en cómo «{kw}» se relaciona con los objetivos de tu investigación.",
    "¿Qué decisiones de diseño tomaste respecto a «{kw}» y por qué?",
)
RESPUESTAS = (
    "El problema central surge de una necesidad real detectada en el contexto de estudio; "
    "la propuesta lo aborda con un enfoque sistemático y medible.",
    "Definí los objetivos de forma operativa y los verifiqué con indicadores concretos a lo "
    "largo del desarrollo, asegurando trazabilidad entre objetivo y resultado.",
    "La metodología es mixta: una fase exploratoria para caracterizar el problema y una fase "
    "de validación con datos, lo que da solidez a las conclusiones.",
    "Los resultados muestran una mejora consistente frente a la línea base, y se sostienen al "
    "contrastarlos con la literatura del área.",
    "Reconozco limitaciones de alcance y de muestra; las mitigué documentando supuestos y "
    "proponiendo réplicas en trabajo futuro.",
    "La principal diferencia es la integración de componentes que antes se abordaban por "
    "separado, lo que aporta valor práctico.",
)
OBS_PROFUNDA = (
    "Respuesta clara, bien fundamentada y conectada con la evidencia del documento.",
    "Argumentación sólida; demuestra dominio del marco teórico y de los resultados.",
)
OBS_ADECUADA = (
    "Respuesta correcta; podría reforzarse citando resultados concretos del estudio.",
    "Buena base conceptual; conviene precisar la relación causa-efecto.",
)
OBS_SUPERFICIAL = (
    "Respuesta general; falta profundidad y vínculo con la evidencia presentada.",
    "Se queda en lo descriptivo; debe sustentar mejor las afirmaciones.",
)
NOTIFICACIONES = (
    ("Análisis de documento listo", "Una de tus tesis fue analizada. Revisa el informe."),
    ("Simulación completada", "Ya tienes el resultado de una defensa simulada."),
    ("Recordatorio", "Sigue practicando tu defensa para mejorar tu nivel."),
)
RESUMEN_DEFENSA = (
    "Buen dominio del tema; cuida el contacto visual y reduce las muletillas.",
    "Defensa sólida y bien estructurada; mantén el ritmo de exposición.",
    "Demuestra preparación; refuerza la conexión entre discurso y documento.",
)
TRANSCRIPCIONES = (
    "La investigación se enfocó en resolver el problema planteado mediante…",
    "Los resultados obtenidos confirman la hipótesis inicial porque…",
    "En cuanto a la metodología, se eligió un enfoque que permite…",
)
BITACORA_ACCION = "DOCUMENTO_ANALIZADO"
_STOP = {
    "tesis", "para", "como", "este", "esta", "sobre", "entre", "desde", "mtic", "una", "los",
    "las", "del", "con", "por", "que", "mediante", "basado", "aplicacion", "aplicación",
}


# --- Utilidades ----------------------------------------------------------------------------
def _ascii(texto: str) -> str:
    return "".join(c for c in unicodedata.normalize("NFKD", texto) if not unicodedata.combining(c))


def autor_de(nombre_archivo: str) -> str:
    """'TESIS-Ana Luisa Vázquez Pardo-MTIC.pdf' -> 'Ana Luisa Vázquez Pardo'."""
    base = nombre_archivo.removesuffix(".pdf")
    base = re.sub(r"^TESIS[-\s]*", "", base, flags=re.IGNORECASE)
    base = re.sub(r"[-\s]*MTIC$", "", base, flags=re.IGNORECASE)
    return re.sub(r"\s+", " ", base).strip()


def keywords_de(titulo: str, n: int = 2) -> list[str]:
    palabras = [p for p in re.findall(r"[a-záéíóúñ]{6,}", titulo.lower()) if _ascii(p) not in _STOP]
    vistas: list[str] = []
    for p in palabras:
        if p not in vistas:
            vistas.append(p)
    return vistas[:n]


def dias_atras(dias: int) -> datetime:
    return now_naive_utc() - timedelta(days=dias)


# --- Evaluación documental con el ML LOCAL (sin AWS ni Gemini) ------------------------------
_EXTRACTOR = DocumentoFeatures(None, None)  # comprehend=None, bedrock=None -> fallback local


def evaluar_local(pdf: Path) -> tuple[dict[str, float], str, list[str], bool]:
    """Lee el PDF, calcula features locales y predice el nivel con el RandomForest propio.

    Devuelve (features, nivel, factores_a_reforzar, revision_sugerida). Si el PDF no se puede
    leer/evaluar, cae a una evaluación sintética determinista (para no romper el seed).
    """
    texto = ""
    try:
        texto = extraer_texto(pdf, "PDF")
    except Exception as exc:  # PDF ilegible / corrupto
        log.warning("  ! no se pudo leer %s (%s); uso nivel sintético", pdf.name, exc)
    if not texto.strip():
        return _features_sinteticas(pdf.name)
    try:
        features = _EXTRACTOR.calcular(texto)
        juicio = predictor.predecir("documento", features)
    except Exception as exc:  # extracción/modelo no disponible
        log.warning("  ! no se pudo evaluar %s (%s); uso nivel sintético", pdf.name, exc)
        return _features_sinteticas(pdf.name)
    return features, str(juicio["nivel"]), list(juicio["factores_a_reforzar"]), bool(
        juicio["revision_sugerida"]
    )


def _features_sinteticas(semilla: str) -> tuple[dict[str, float], str, list[str], bool]:
    rnd = random.Random(semilla)
    features = {
        "coherencia_objetivos_resultados": round(rnd.uniform(0.45, 0.9), 3),
        "cohesion_secciones": round(rnd.uniform(0.45, 0.9), 3),
        "completitud_estructural": round(rnd.uniform(0.6, 1.0), 3),
        "formalidad_redaccion": round(rnd.uniform(0.5, 0.9), 3),
        "claridad_problema": round(rnd.uniform(0.45, 0.9), 3),
        "densidad_referencias": round(rnd.uniform(0.3, 0.85), 3),
    }
    try:
        juicio = predictor.predecir("documento", features)
        return features, str(juicio["nivel"]), list(juicio["factores_a_reforzar"]), bool(
            juicio["revision_sugerida"]
        )
    except Exception:  # sin modelo .pkl
        media = sum(features.values()) / len(features)
        nivel = "ALTO" if media >= 0.75 else "MEDIO" if media >= 0.55 else "BAJO"
        return features, nivel, rubrica.factores_debiles("documento", features), False


def _degradar(features: dict[str, float], factor: float) -> dict[str, float]:
    return {k: round(max(0.0, v * factor), 3) for k, v in features.items()}


def observaciones_de(
    features: dict[str, float], factores: list[str]
) -> list[tuple[str, str, str, str | None]]:
    """(categoria, severidad, descripcion, ubicacion) — refleja aws._observaciones."""
    obs: list[tuple[str, str, str, str | None]] = []
    if features.get("coherencia_objetivos_resultados", 1.0) < 0.5:
        obs.append((
            "COHERENCIA", "alta",
            "Baja coherencia entre los objetivos y los resultados/conclusiones. Qué hacer: "
            "asegúrate de que cada objetivo tenga un resultado que lo responda.",
            "Capítulo 1 y conclusiones",
        ))
    if features.get("densidad_referencias", 1.0) < 0.3:
        obs.append((
            "NORMAS", "baja",
            "Se detectaron pocas referencias o citas. Qué hacer: respalda las afirmaciones "
            "clave con citas y verifica la bibliografía.",
            "Referencias",
        ))
    for consejo in rubrica.consejos("documento", factores, features):
        obs.append(("SUGERENCIA", "media", f"Para subir de nivel: {consejo}.", None))
    return obs


def resumen_auditoria(nivel: str, features: dict[str, float], factores: list[str]) -> str:
    mejoras = rubrica.consejos("documento", factores, features)
    guia = (
        f"Para mejorar: {'; '.join(mejoras)}."
        if mejoras
        else "Ya cumple los objetivos del nivel; mantén la calidad."
    )
    return f"Nivel del documento: {nivel}. {guia}"


# --- Limpieza idempotente (--reset) --------------------------------------------------------
def _ejec(ses: Session, stmt: object) -> None:
    ses.execute(stmt.execution_options(synchronize_session=False))  # type: ignore[attr-defined]


def resetear_cuenta(ses: Session, user: Usuario) -> None:
    """Borra SOLO lo sembrado en la cuenta destino (docs 'Tesis MTIC — …' y lo que cuelga),
    sin tocar los documentos/sesiones REALES del usuario."""
    doc_ids = select(Documento.id).where(
        Documento.usuario_id == user.id, Documento.titulo.like(f"{DOC_PREFIX}%")
    )
    ver_ids = select(VersionDocumento.id).where(VersionDocumento.documento_id.in_(doc_ids))
    res_ids = select(ResultadoAuditoria.id).where(ResultadoAuditoria.version_id.in_(ver_ids))
    ses_ids = select(SesionSimulacion.id).where(
        SesionSimulacion.usuario_id == user.id,
        SesionSimulacion.version_documento_id.in_(ver_ids),
    )
    preg_ids = select(PreguntaTribunal.id).where(PreguntaTribunal.sesion_id.in_(ses_ids))
    resp_ids = select(RespuestaEstudiante.id).where(RespuestaEstudiante.pregunta_id.in_(preg_ids))

    _ejec(ses, delete(Bitacora).where(
        Bitacora.actor_id == user.id, Bitacora.accion == BITACORA_ACCION,
        Bitacora.entidad_id.in_(ver_ids),
    ))
    _ejec(ses, delete(MetricaBiometrica).where(MetricaBiometrica.sesion_id.in_(ses_ids)))
    _ejec(ses, delete(EvaluacionRespuesta).where(EvaluacionRespuesta.respuesta_id.in_(resp_ids)))
    _ejec(ses, delete(RespuestaEstudiante).where(RespuestaEstudiante.pregunta_id.in_(preg_ids)))
    _ejec(ses, delete(PreguntaTribunal).where(PreguntaTribunal.sesion_id.in_(ses_ids)))
    _ejec(ses, delete(ResultadoSimulacion).where(ResultadoSimulacion.sesion_id.in_(ses_ids)))
    _ejec(ses, delete(SesionSimulacion).where(SesionSimulacion.id.in_(ses_ids)))
    _ejec(ses, delete(AlertaEtica).where(AlertaEtica.version_id.in_(ver_ids)))
    _ejec(ses, delete(Observacion).where(Observacion.resultado_id.in_(res_ids)))
    _ejec(ses, delete(ResultadoAuditoria).where(ResultadoAuditoria.version_id.in_(ver_ids)))
    _ejec(ses, delete(VersionDocumento).where(VersionDocumento.id.in_(ver_ids)))
    _ejec(ses, delete(Documento).where(Documento.id.in_(doc_ids)))
    _ejec(ses, delete(Pago).where(
        Pago.usuario_id == user.id, Pago.stripe_checkout_session_id.like(f"{PAGO_PREFIX}%"),
    ))
    log.info("Reset: datos sembrados de %s eliminados.", user.email)


def resetear_legacy(ses: Session) -> None:
    """Elimina las cuentas del seed anterior (1 por tesis) en @seed.tesisguard.local y todo
    lo que cuelga de ellas, además del admin seed."""
    uids = select(Usuario.id).where(Usuario.email.like(f"%{LEGACY_DOMAIN}"))
    doc_ids = select(Documento.id).where(Documento.usuario_id.in_(uids))
    ver_ids = select(VersionDocumento.id).where(VersionDocumento.documento_id.in_(doc_ids))
    res_ids = select(ResultadoAuditoria.id).where(ResultadoAuditoria.version_id.in_(ver_ids))
    ses_ids = select(SesionSimulacion.id).where(SesionSimulacion.usuario_id.in_(uids))
    preg_ids = select(PreguntaTribunal.id).where(PreguntaTribunal.sesion_id.in_(ses_ids))
    resp_ids = select(RespuestaEstudiante.id).where(RespuestaEstudiante.pregunta_id.in_(preg_ids))

    for stmt in (
        delete(Bitacora).where(Bitacora.actor_id.in_(uids)),
        delete(MetricaBiometrica).where(MetricaBiometrica.sesion_id.in_(ses_ids)),
        delete(EvaluacionRespuesta).where(EvaluacionRespuesta.respuesta_id.in_(resp_ids)),
        delete(RespuestaEstudiante).where(RespuestaEstudiante.pregunta_id.in_(preg_ids)),
        delete(PreguntaTribunal).where(PreguntaTribunal.sesion_id.in_(ses_ids)),
        delete(ResultadoSimulacion).where(ResultadoSimulacion.sesion_id.in_(ses_ids)),
        delete(SesionSimulacion).where(SesionSimulacion.usuario_id.in_(uids)),
        delete(AlertaEtica).where(AlertaEtica.version_id.in_(ver_ids)),
        delete(Observacion).where(Observacion.resultado_id.in_(res_ids)),
        delete(ResultadoAuditoria).where(ResultadoAuditoria.version_id.in_(ver_ids)),
        delete(VersionDocumento).where(VersionDocumento.documento_id.in_(doc_ids)),
        delete(Documento).where(Documento.usuario_id.in_(uids)),
        delete(NotificacionUsuario).where(NotificacionUsuario.usuario_id.in_(uids)),
        delete(Pago).where(Pago.usuario_id.in_(uids)),
        delete(Suscripcion).where(Suscripcion.usuario_id.in_(uids)),
        delete(Usuario).where(Usuario.email.like(f"%{LEGACY_DOMAIN}")),
    ):
        _ejec(ses, stmt)
    log.info("Reset: cuentas del seed anterior (1 por tesis) eliminadas.")


# --- Asegurar entidades base ---------------------------------------------------------------
def asegurar_plan(ses: Session) -> PlanSuscripcion:
    plan = ses.execute(
        select(PlanSuscripcion).where(PlanSuscripcion.nombre == "Plan Anual (seed)")
    ).scalar_one_or_none()
    if plan is None:
        plan = PlanSuscripcion(
            nombre="Plan Anual (seed)", precio=Decimal("49.99"), moneda="USD",
            periodo_dias=365, activo=True,
        )
        ses.add(plan)
        ses.flush()
    return plan


def asegurar_admin(ses: Session, pwd_hash: str) -> Usuario:
    """Admin para resolver alertas de ética. Reusa admin@tesisguard.com si existe."""
    admin = ses.execute(
        select(Usuario).where(Usuario.rol == RolUsuario.ADMINISTRADOR).order_by(Usuario.id)
    ).scalars().first()
    if admin is not None:
        return admin
    admin = Usuario(
        nombre="Coordinación Académica", email=ADMIN_EMAIL, password_hash=pwd_hash,
        rol=RolUsuario.ADMINISTRADOR, activo=True,
        created_at=dias_atras(300), updated_at=dias_atras(300),
    )
    ses.add(admin)
    ses.flush()
    return admin


def asegurar_cuenta(ses: Session, email: str, pwd_hash: str, plan: PlanSuscripcion) -> Usuario:
    """Cuenta destino del histórico. La crea si no existe; le fija la contraseña conocida y
    asegura una suscripción ACTIVA (para que la simulación/tribunal no exija pagar)."""
    user = ses.execute(select(Usuario).where(Usuario.email == email)).scalar_one_or_none()
    if user is None:
        user = Usuario(
            nombre="Estudiante Demo", email=email, password_hash=pwd_hash,
            rol=RolUsuario.ESTUDIANTE, activo=True,
            created_at=dias_atras(300), updated_at=dias_atras(300),
        )
        ses.add(user)
        ses.flush()
        log.info("Cuenta destino creada: %s", email)
    else:
        user.password_hash = pwd_hash  # garantizar login con la contraseña conocida
        log.info("Cuenta destino existente: %s (contraseña fijada a %s)", email, PASSWORD)
    activa = ses.execute(
        select(Suscripcion).where(
            Suscripcion.usuario_id == user.id, Suscripcion.estado == EstadoSuscripcion.ACTIVA
        )
    ).first()
    if activa is None:
        inicio = dias_atras(300)
        ses.add(Suscripcion(
            usuario_id=user.id, plan_id=plan.id, estado=EstadoSuscripcion.ACTIVA,
            fecha_inicio=inicio, fecha_fin=inicio + timedelta(days=365),
            created_at=inicio, updated_at=inicio,
        ))
    ses.flush()
    return user


# --- Construcción del histórico (todo en la cuenta destino) --------------------------------
def sembrar_tesis(
    ses: Session, pdf: Path, idx: int, user: Usuario, admin: Usuario, eval_real: bool,
) -> None:
    """Crea un documento (tesis) en la cuenta destino: versiones evaluadas + auditoría +
    alerta ética opcional + una simulación con tribunal completo."""
    autor = autor_de(pdf.name)
    titulo = f"{DOC_PREFIX}{autor}"
    rnd = random.Random(f"{titulo}:{idx}")
    subido_hace = rnd.randint(60, 280)  # días desde que subió esta tesis

    doc = Documento(
        usuario_id=user.id, titulo=titulo, estado_etico=EstadoEticaTesis.LIMPIO,
        created_at=dias_atras(subido_hace), updated_at=dias_atras(subido_hace),
    )
    ses.add(doc)
    ses.flush()

    feats, nivel, factores, _rev = (
        evaluar_local(pdf) if eval_real else _features_sinteticas(pdf.name)
    )
    n_versiones = rnd.randint(1, 3)
    nivel_anterior: str | None = None
    ultima: VersionDocumento | None = None
    for v in range(1, n_versiones + 1):
        es_ultima = v == n_versiones
        if es_ultima:
            f_v, niv_v, fac_v = feats, nivel, factores
        else:
            f_v = _degradar(feats, 0.80 + 0.05 * v)
            try:
                j = predictor.predecir("documento", f_v)
                niv_v, fac_v = str(j["nivel"]), list(j["factores_a_reforzar"])
            except Exception:
                niv_v, fac_v = nivel, factores
        fecha_v = dias_atras(subido_hace - (v - 1) * 18)
        version = VersionDocumento(
            documento_id=doc.id, numero_version=v,
            archivo_url=f"/media/seed/{doc.id}/v{v}.pdf",
            formato=FormatoDocumento.PDF, estado_analisis=EstadoAnalisis.COMPLETADO,
            created_at=fecha_v,
        )
        ses.add(version)
        ses.flush()
        ultima = version

        comparacion = None
        if nivel_anterior is not None:
            rank = {"BAJO": 0, "MEDIO": 1, "ALTO": 2}
            comparacion = {
                "version_anterior_numero": v - 1,
                "nivel_anterior": nivel_anterior,
                "nivel_actual": niv_v,
                "tendencia": (
                    "mejoro" if rank[niv_v] > rank[nivel_anterior]
                    else "empeoro" if rank[niv_v] < rank[nivel_anterior] else "igual"
                ),
            }
        resultado = ResultadoAuditoria(
            version_id=version.id, nivel_documento=NivelPreparacion(niv_v),
            resumen=resumen_auditoria(niv_v, f_v, fac_v),
            features=f_v, comparacion=comparacion, created_at=fecha_v,
        )
        ses.add(resultado)
        ses.flush()
        for cat, sev, desc, ubic in observaciones_de(f_v, fac_v):
            ses.add(Observacion(
                resultado_id=resultado.id, categoria=CategoriaObservacion(cat),
                severidad=sev, descripcion=desc, ubicacion=ubic,
            ))
        nivel_anterior = niv_v

    assert ultima is not None

    # Alerta de ética en ~1 de cada 4 tesis.
    if idx % 4 == 1:
        estado = rnd.choice([EstadoAlertaEtica.PENDIENTE, EstadoAlertaEtica.CONFIRMADA,
                             EstadoAlertaEtica.DESESTIMADA])
        resuelta = estado in (EstadoAlertaEtica.CONFIRMADA, EstadoAlertaEtica.DESESTIMADA)
        ses.add(AlertaEtica(
            version_id=ultima.id, tipo="INVESTIGACION_SERES_HUMANOS",
            fragmento="…se aplicó un cuestionario a los participantes del estudio…",
            estado=estado, decision_admin_id=admin.id if resuelta else None,
            created_at=dias_atras(subido_hace - 20), updated_at=dias_atras(subido_hace - 15),
        ))
        if estado == EstadoAlertaEtica.CONFIRMADA:
            doc.estado_etico = EstadoEticaTesis.OBSERVADA
        elif estado == EstadoAlertaEtica.PENDIENTE:
            doc.estado_etico = EstadoEticaTesis.EN_REVISION

    # Una simulación de defensa con tribunal completo sobre la última versión.
    keywords = keywords_de(titulo) or ["tu propuesta"]
    fecha_sim = dias_atras(max(1, subido_hace - 30))
    sesion = SesionSimulacion(
        usuario_id=user.id, version_documento_id=ultima.id,
        nivel_dificultad=rnd.choice(list(NivelDificultad)), estado=EstadoSesion.FINALIZADA,
        fecha_inicio=fecha_sim, fecha_fin=fecha_sim + timedelta(minutes=18),
        created_at=fecha_sim,
    )
    ses.add(sesion)
    ses.flush()

    preguntas = list(PREGUNTAS_GENERICAS)
    preguntas[1] = PREGUNTAS_TEMA[0].format(kw=keywords[0])
    if len(keywords) > 1:
        preguntas[4] = PREGUNTAS_TEMA[1].format(kw=keywords[1])
    base = {"ALTO": 8.2, "MEDIO": 6.4, "BAJO": 4.6}[nivel]
    puntuaciones: list[float] = []
    for orden, texto_p in enumerate(preguntas, start=1):
        t_preg = fecha_sim + timedelta(minutes=orden)
        preg = PreguntaTribunal(sesion_id=sesion.id, orden=orden, texto=texto_p, created_at=t_preg)
        ses.add(preg)
        ses.flush()
        resp = RespuestaEstudiante(
            pregunta_id=preg.id, texto=rnd.choice(RESPUESTAS),
            audio_url=f"/media/seed/{doc.id}/s/r{orden}.mp3", created_at=t_preg,
        )
        ses.add(resp)
        ses.flush()
        punt = round(min(10.0, max(1.0, base + rnd.uniform(-1.2, 1.2))), 2)
        puntuaciones.append(punt)
        if punt >= 7.5:
            prof, obs = "PROFUNDA", rnd.choice(OBS_PROFUNDA)
        elif punt >= 5.5:
            prof, obs = "ADECUADA", rnd.choice(OBS_ADECUADA)
        else:
            prof, obs = "SUPERFICIAL", rnd.choice(OBS_SUPERFICIAL)
        ses.add(EvaluacionRespuesta(
            respuesta_id=resp.id, puntuacion=Decimal(str(punt)),
            observaciones=obs, profundidad=prof, created_at=t_preg,
        ))

    for m in range(3):
        ses.add(MetricaBiometrica(
            sesion_id=sesion.id, postura_score=Decimal(str(rnd.randint(60, 92))),
            muletillas_conteo=rnd.randint(1, 10), ritmo_wpm=rnd.randint(110, 150),
            pausas_largas_conteo=rnd.randint(0, 4),
            contacto_visual_pct=Decimal(str(rnd.randint(55, 92))),
            transcripcion_texto=rnd.choice(TRANSCRIPCIONES),
            momento=fecha_sim + timedelta(minutes=3 + m * 4),
            created_at=fecha_sim + timedelta(minutes=3 + m * 4),
        ))

    dominio = round(sum(puntuaciones) / len(puntuaciones), 2)
    oratoria, no_verbal = rnd.randint(60, 92), rnd.randint(58, 90)
    coher_doc = round(feats["coherencia_objetivos_resultados"] * 100, 2)
    compuesto = (dominio * 10 + oratoria + no_verbal) / 3
    niv_def = "ALTO" if compuesto >= 75 else "MEDIO" if compuesto >= 55 else "BAJO"
    ses.add(ResultadoSimulacion(
        sesion_id=sesion.id, nivel_defensa=NivelPreparacion(niv_def),
        oratoria_score=Decimal(str(oratoria)),
        comunicacion_no_verbal_score=Decimal(str(no_verbal)),
        dominio_score=Decimal(str(dominio)),
        coherencia_documento_score=Decimal(str(coher_doc)),
        resumen=rnd.choice(RESUMEN_DEFENSA),
        confianza=Decimal(str(round(rnd.uniform(0.7, 0.95), 3))),
        features={"oratoria": oratoria, "dominio": dominio, "no_verbal": no_verbal},
        created_at=fecha_sim + timedelta(minutes=18),
    ))

    ses.add(Bitacora(
        actor_id=user.id, accion=BITACORA_ACCION, entidad="version_documento",
        entidad_id=ultima.id, metadata_={"nivel": nivel, "titulo": titulo},
        created_at=dias_atras(subido_hace),
    ))
    log.info("+ %-34s nivel=%s versiones=%d defensa=%s", autor, nivel, n_versiones, niv_def)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Seed de datos históricos en UNA cuenta.")
    parser.add_argument("--cuenta", default=CUENTA_DEFECTO, help="email de la cuenta destino")
    parser.add_argument("--limit", type=int, default=0, help="máximo de tesis (0=todas)")
    parser.add_argument("--reset", action="store_true", help="borra lo sembrado antes")
    parser.add_argument("--sin-evaluacion-real", action="store_true",
                        help="no abre los PDFs; usa niveles sintéticos")
    args = parser.parse_args(argv)

    if not DIR_TESIS.is_dir():
        log.error("No existe la carpeta de tesis: %s", DIR_TESIS)
        return 1
    pdfs = sorted(DIR_TESIS.glob("*.pdf"))
    if args.limit > 0:
        pdfs = pdfs[: args.limit]
    if not pdfs:
        log.error("No se encontraron PDFs en %s", DIR_TESIS)
        return 1

    eval_real = not args.sin_evaluacion_real
    log.info("Conectando a %s", settings.database_url.split("@")[-1])
    log.info("Cuenta destino: %s | %d tesis | evaluación %s",
             args.cuenta, len(pdfs), "REAL (ML local)" if eval_real else "sintética")

    engine = create_engine(settings.database_url, future=True)
    pwd_hash = hash_password(PASSWORD)
    with Session(engine) as ses:
        plan = asegurar_plan(ses)
        user = asegurar_cuenta(ses, args.cuenta, pwd_hash, plan)
        if args.reset:
            resetear_cuenta(ses, user)
            resetear_legacy(ses)
            ses.commit()
        admin = asegurar_admin(ses, pwd_hash)
        ses.commit()
        for idx, pdf in enumerate(pdfs):
            try:
                sembrar_tesis(ses, pdf, idx, user, admin, eval_real)
                ses.commit()
            except Exception:
                ses.rollback()
                log.exception("Error sembrando %s; se continúa", pdf.name)
        # Pagos del histórico (marcados) y notificaciones de la cuenta.
        rnd = random.Random(args.cuenta)
        for k in range(3):
            fecha = dias_atras(280 - k * 60)
            ses.add(Pago(
                usuario_id=user.id, plan_id=plan.id, monto=plan.precio, moneda=plan.moneda,
                estado=EstadoPago.PAGADO,
                stripe_checkout_session_id=f"{PAGO_PREFIX}cs_{user.id}_{k}",
                stripe_payment_intent_id=f"{PAGO_PREFIX}pi_{user.id}_{k}",
                created_at=fecha, updated_at=fecha,
            ))
        for titulo_n, cuerpo_n in NOTIFICACIONES:
            ses.add(NotificacionUsuario(
                usuario_id=user.id, titulo=titulo_n, cuerpo=cuerpo_n,
                leida=rnd.random() < 0.5, created_at=dias_atras(40),
            ))
        ses.commit()

    log.info("Listo. Todo en la cuenta %s (contraseña: %s).", args.cuenta, PASSWORD)
    return 0


if __name__ == "__main__":
    sys.exit(main())
