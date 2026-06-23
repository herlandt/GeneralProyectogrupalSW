#!/bin/bash
# user-data: se ejecuta UNA vez al primer arranque de la EC2 (como root).
# Instala Docker, baja el código desde S3 y levanta el backend en HTTP:8000.
set -xe
exec > /var/log/tesisguard-deploy.log 2>&1

dnf install -y docker unzip
systemctl enable --now docker

# AWS CLI v2 (para bajar el bundle con el rol de la instancia)
curl -fsSL https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip -o /tmp/awscliv2.zip
unzip -q /tmp/awscliv2.zip -d /tmp && /tmp/aws/install

# Plugins docker compose v2 + buildx (este último lo exige 'docker compose build')
mkdir -p /usr/libexec/docker/cli-plugins
curl -fsSL https://github.com/docker/compose/releases/latest/download/docker-compose-linux-x86_64 -o /usr/libexec/docker/cli-plugins/docker-compose
chmod +x /usr/libexec/docker/cli-plugins/docker-compose
curl -fsSL https://github.com/docker/buildx/releases/download/v0.18.0/buildx-v0.18.0.linux-amd64 -o /usr/libexec/docker/cli-plugins/docker-buildx
chmod +x /usr/libexec/docker/cli-plugins/docker-buildx

# Código
mkdir -p /opt/tesisguard
aws s3 cp s3://tesisguard-deploy-217517350542/bundle.tgz /tmp/bundle.tgz --region us-east-1
tar -xzf /tmp/bundle.tgz -C /opt/tesisguard
cd /opt/tesisguard/deploy

# .env con secretos generados en la instancia (la clave de BD debe coincidir en ambos sitios)
DBPASS=$(openssl rand -hex 16)
cat > .env <<ENV
APP_NAME=TesisGuard
APP_ENV=production
DEBUG=false
POSTGRES_USER=tesisguard
POSTGRES_PASSWORD=$DBPASS
POSTGRES_DB=tesisguard
DATABASE_URL=postgresql+psycopg://tesisguard:$DBPASS@db:5432/tesisguard
JWT_SECRET=$(openssl rand -hex 32)
JWT_ALGORITHM=HS256
JWT_EXPIRE_MINUTES=30
INTERNAL_API_TOKEN=$(openssl rand -hex 24)
AWS_PROFILE=
AWS_REGION=us-east-1
ANALYSIS_BACKEND=aws
BIOMETRIC_BACKEND=aws
TRIBUNAL_LLM_BACKEND=aws
TTS_BACKEND=aws
TRANSCRIPTION_BACKEND=aws
GEMINI_API_KEY=
DEEPSEEK_API_KEY=
TEXTRACT_BUCKET=tesisguard-textract-217517350542
BEDROCK_EMBEDDINGS_MODEL=amazon.titan-embed-text-v2:0
STRIPE_SECRET_KEY=
STRIPE_WEBHOOK_SECRET=
CORS_ORIGINS=*
FRONTEND_BASE_URL=http://localhost
DOMINIO=localhost
ENV

docker compose -f docker-compose.yml -f docker-compose.http.yml up -d --build db api
