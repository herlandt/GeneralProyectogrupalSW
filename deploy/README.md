# Despliegue del backend de TesisGuard en AWS (EC2)

Todo lo necesario para **desplegar el backend** (FastAPI) en una **EC2 propia**, separada de
tu otro proyecto, pensada para **apagarla cuando no la uses y volver a levantarla rápido**.
El frontend irá en **Vercel** después (al final hay una nota).

---

## 1. Cómo funciona este despliegue

Una sola instancia EC2 corre **3 contenedores** con Docker Compose:

| Contenedor | Para qué |
|---|---|
| `api` | El backend FastAPI (uvicorn). Corre las migraciones al arrancar. |
| `db` | PostgreSQL 18 (con un volumen que **conserva los datos** entre reinicios). |
| `caddy` | Proxy con **HTTPS automático** (Let's Encrypt) y WebSockets (necesario para Vercel). |

**Por qué una EC2 con todo dentro (y no RDS, etc.):** así **todo se apaga junto** al parar la
instancia y vuelve solo al encenderla. Es lo más barato y simple para parar/levantar a demanda.

> Lo **pesado de IA** (Transcribe, Rekognition, Comprehend, Bedrock/Titan, Textract) corre en
> servicios gestionados de AWS, **no** en la EC2. Por eso la instancia puede ser pequeña.

### ¿Qué instancia?

| Opción | vCPU / RAM | Cuándo |
|---|---|---|
| **`t3.small`** ✅ recomendada | 2 / 2 GB | Holgada para FastAPI + Postgres + scikit-learn. |
| `t3.micro` | 2 / 1 GB | Capa gratuita (12 meses). Va justa: **añade 2 GB de swap** (abajo). |
| `t3.medium` | 2 / 4 GB | Solo si subes documentos enormes y notas que falta RAM. |

- **Región:** `us-east-1` (la misma de tu cuenta/AWS CLI).
- **Disco:** 30 GB gp3.
- **AMI:** Amazon Linux 2023 (o Ubuntu 24.04).
- Es una instancia **nueva e independiente**: parar/arrancar esta **no afecta** a tu otro proyecto.

---

## 2. Crear la instancia (consola EC2)

1. **Launch instance** → nombre `tesisguard`.
2. **AMI:** Amazon Linux 2023. **Tipo:** `t3.small`.
3. **Key pair:** crea/usa una para SSH.
4. **Security group** (firewall), reglas de entrada:
   - `22` (SSH) — **solo tu IP**.
   - `80` (HTTP) — `0.0.0.0/0` (Caddy lo usa para emitir el certificado).
   - `443` (HTTPS) — `0.0.0.0/0`.
   - *(opcional, solo para una prueba rápida sin dominio)* `8000` — tu IP.
5. **Storage:** 30 GB gp3.
6. Lanza la instancia.

### IP estable (para que el dominio no cambie al parar/arrancar)

Al **parar y arrancar** una EC2, su IP pública cambia. Dos opciones:

- **Elastic IP** (recomendado): EC2 → *Elastic IPs* → *Allocate* → *Associate* a la instancia.
  IP fija para siempre. (Nota: una Elastic IP cobra ~$0,005/h **solo mientras la instancia está
  apagada**; con la instancia encendida es gratis.)
- **DuckDNS** (gratis, sin Elastic IP): usas un subdominio gratis y actualizas la IP al arrancar
  (ver paso 6). Evitas el micro-cobro de la Elastic IP.

---

## 3. Rol IAM (para que el backend use AWS **sin llaves**)

No pongas claves de AWS en ningún archivo. La EC2 usará un **rol**:

1. IAM → *Policies* → *Create policy* → pestaña JSON → pega el contenido de
   [`iam-policy.json`](./iam-policy.json). Cambia `TU_BUCKET_TEXTRACT` por tu bucket real.
   Nómbrala `tesisguard-backend`.
2. IAM → *Roles* → *Create role* → *AWS service: EC2* → adjunta la política `tesisguard-backend`.
   Nómbralo `tesisguard-ec2`.
3. EC2 → tu instancia → *Actions → Security → Modify IAM role* → asigna `tesisguard-ec2`.

Con esto, `boto3` toma las credenciales del rol automáticamente (por eso en el `.env`
**`AWS_PROFILE` va vacío**).

### Habilitar Bedrock (Titan)

Bedrock → *Model access* (en `us-east-1`) → habilita **Amazon Titan Text Embeddings V2**.
Sin esto, el análisis cae al modo léxico de respaldo (funciona, pero peor coherencia).

### Bucket S3 para Textract

S3 → *Create bucket* en `us-east-1`, p.ej. `tesisguard-textract-<algo-único>`. Ponlo en el
`.env` (`TEXTRACT_BUCKET`) y en la política IAM.

---

## 4. Instalar Docker en la EC2

Conéctate por SSH y ejecuta:

```bash
bash setup-ec2.sh
```

Cierra y reabre el SSH (para usar `docker` sin `sudo`).

---

## 5. Subir el código a la EC2

En la EC2 debe quedar **la misma estructura** que en tu PC (deploy/ junto a GrupalBackedSW):

```
~/proyecto-grupal/
├── GrupalBackedSW/     (el backend)
└── deploy/             (esta carpeta)
```

Desde tu PC (PowerShell), con `scp` (ajusta la ruta de la key y la IP):

```powershell
cd "C:\Users\Isael Ortiz\Documents\proyecto grupal"
scp -i ruta\a\tu-key.pem -r GrupalBackedSW deploy ec2-user@TU_IP:~/proyecto-grupal/
```

> En Amazon Linux el usuario SSH es `ec2-user`; en Ubuntu es `ubuntu`.
> `.venv/` no hace falta (la imagen instala todo); puedes excluirlo para ir más rápido.

---

## 6. Configurar y levantar

```bash
cd ~/proyecto-grupal/deploy
cp .env.example .env
nano .env          # rellena claves, bucket, dominio y dominio de Vercel
```

Genera los secretos con `openssl rand -hex 32` (JWT) y `openssl rand -hex 24` (interno).

### Dominio + HTTPS

`DOMINIO` en el `.env` debe apuntar a la IP de la EC2:
- **DuckDNS (gratis):** crea un subdominio en https://www.duckdns.org y pon ahí la IP pública.
  Para reapuntarlo al arrancar (si no usas Elastic IP):
  `curl "https://www.duckdns.org/update?domains=TUSUB&token=TUTOKEN&ip="`
- **Tu propio dominio:** crea un registro **A** → IP de la EC2.

### Arrancar

```bash
docker compose up -d --build
docker compose logs -f api      # verás: migraciones -> "Application startup complete"
```

Comprueba: `https://TU_DOMINIO/health` → `{"status":"ok"}`.

> **Prueba sin dominio (rápida):** descomenta el bloque `ports: - "8000:8000"` del `api` en
> `docker-compose.yml`, abre el `8000` en el Security Group y entra a `http://TU_IP:8000/health`.
> Para Vercel sí necesitarás el dominio + HTTPS (Caddy).

---

## 7. Parar y volver a levantar (lo que pediste)

**Parar (deja de cobrar cómputo):** consola EC2 → tu instancia → **Instance state → Stop**.
Los datos (Postgres y documentos) **se conservan** en el disco EBS.

**Levantar:** consola EC2 → **Start**. Como los contenedores tienen `restart: unless-stopped`
y Docker arranca con el sistema, **la app vuelve sola** en ~1–2 min. Si actualizaste el código,
entra por SSH y:

```bash
cd ~/proyecto-grupal/deploy && docker compose up -d --build
```

**Mientras está apagada solo pagas:** el disco EBS (~$2–3/mes por 30 GB) y la Elastic IP si usas
una (~$3/mes). El cómputo (lo caro) **no se cobra** con la instancia parada.

Comandos útiles:

```bash
docker compose ps           # estado
docker compose logs -f api  # logs del backend (verás "Análisis 2º plano: COMPLETADO")
docker compose down         # baja los contenedores (sin borrar datos)
docker compose down -v      # ¡CUIDADO! borra también los datos (Postgres + media)
```

---

## 8. Actualizar a una versión nueva del código

```bash
# sube los cambios (scp) y luego:
cd ~/proyecto-grupal/deploy
docker compose up -d --build   # reconstruye api y reaplica migraciones
```

---

## 9. Frontend en Vercel (después)

1. Despliega `GrupalFrontSW` en Vercel.
2. Apunta el frontend al backend: la URL base de la API = `https://TU_DOMINIO/api/v1`
   (y las WebSockets a `wss://TU_DOMINIO/...`). Configúralo en el `environment` de Angular.
3. En el `.env` del backend pon el dominio de Vercel en `CORS_ORIGINS` y `FRONTEND_BASE_URL`,
   y reinicia: `docker compose up -d`.

---

## Problemas frecuentes

- **El certificado no se emite:** revisa que el `80` y `443` estén abiertos y que `DOMINIO`
  resuelva a la IP de la EC2 (`nslookup TU_DOMINIO`). Mira `docker compose logs caddy`.
- **`AccessDenied` de AWS:** falta un permiso en la política IAM o el rol no está asociado.
- **Bedrock `AccessDenied`/throttling:** habilita el modelo Titan en *Model access*; el análisis
  igual funciona con el respaldo léxico.
- **t3.micro se queda sin memoria:** añade swap:
  ```bash
  sudo dd if=/dev/zero of=/swapfile bs=1M count=2048
  sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile
  echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
  ```
- **Si falla un wheel de Python 3.14** al construir: cambia la primera línea del `Dockerfile` a
  `FROM python:3.13-slim` y reconstruye.
