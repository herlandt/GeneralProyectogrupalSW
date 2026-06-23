import { Injectable, inject } from '@angular/core';
import { Observable } from 'rxjs';

import { ApiService } from '../../../core/services/api.service';

export interface Pregunta {
  id: number;
  sesion_id: number;
  orden: number;
  texto: string;
  created_at: string;
  /** true si ya tiene respuesta: el tribunal reanuda en la primera pendiente. */
  respondida?: boolean;
  /** Al revisar una sesión finalizada: lo que se respondió y su evaluación (si ya existen). */
  respuesta?: string | null;
  evaluacion?: Evaluacion | null;
}

export interface Evaluacion {
  id: number;
  respuesta_id: number;
  puntuacion: string; // Decimal serializado como string
  observaciones: string | null;
  profundidad: string | null;
  created_at: string;
}

/** Tribunal virtual (CU-16 responder, CU-17 evaluación, RF-06/07). */
@Injectable({ providedIn: 'root' })
export class TribunalService {
  private readonly api = inject(ApiService);

  generarPreguntas(sesionId: number): Observable<Pregunta[]> {
    return this.api.post<Pregunta[]>(`/tribunal/sesiones/${sesionId}/preguntas`, {});
  }

  listarPreguntas(sesionId: number): Observable<Pregunta[]> {
    return this.api.get<Pregunta[]>(`/tribunal/sesiones/${sesionId}/preguntas`);
  }

  responder(
    preguntaId: number,
    texto: string | null,
    atencion?: number | null,
    audioUrl?: string | null,
  ): Observable<Evaluacion> {
    return this.api.post<Evaluacion>(`/tribunal/preguntas/${preguntaId}/respuesta`, {
      texto: texto || null,
      audio_url: audioUrl || null,
      atencion: atencion ?? null,
    });
  }

  evaluacion(preguntaId: number): Observable<Evaluacion> {
    return this.api.get<Evaluacion>(`/tribunal/preguntas/${preguntaId}/evaluacion`);
  }

  /** Audio (MP3) de la pregunta leída por el tribunal (Amazon Polly). */
  vozPregunta(preguntaId: number): Observable<Blob> {
    return this.api.getBlob(`/tribunal/preguntas/${preguntaId}/voz`);
  }

  /** Informe de evaluación del tribunal de la sesión en PDF (CU-17). */
  informePdf(sesionId: number): Observable<Blob> {
    return this.api.getBlob(`/tribunal/sesiones/${sesionId}/informe`);
  }
}
