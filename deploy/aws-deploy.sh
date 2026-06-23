#!/usr/bin/env bash
# ============================================================================
#  Provisión + despliegue del backend de TesisGuard en AWS con la CLI (perfil
#  default), SIN SSH: la EC2 se autodespliega al arrancar (user-data) tomando el
#  código desde S3, y se administra por SSM. Idempotente: se puede re-ejecutar.
#
#  Uso:  bash deploy/aws-deploy.sh
# ============================================================================
set -euo pipefail

export AWS_PROFILE=default
export AWS_DEFAULT_REGION=us-east-1

ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
NAME=tesisguard
SG_NAME=${NAME}-sg
ROLE=${NAME}-ec2
POLICY=${NAME}-backend
DEPLOY_BUCKET=${NAME}-deploy-${ACCOUNT}
TEXTRACT_BUCKET=${NAME}-textract-${ACCOUNT}
INSTANCE_TYPE=t3.small
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)" # carpeta 'proyecto grupal' (tiene GrupalBackedSW y deploy)

echo ">> Cuenta $ACCOUNT, región $AWS_DEFAULT_REGION"

# --- 1) Política + rol IAM + instance profile -------------------------------
POLICY_ARN="arn:aws:iam::${ACCOUNT}:policy/${POLICY}"
if ! aws iam get-policy --policy-arn "$POLICY_ARN" >/dev/null 2>&1; then
	echo ">> Creando política IAM $POLICY"
	# Inyecta el bucket real de Textract en la política antes de crearla.
	sed "s|TU_BUCKET_TEXTRACT|${TEXTRACT_BUCKET}|g" "$HERE/iam-policy.json" >/tmp/td-iam.json
	aws iam create-policy --policy-name "$POLICY" --policy-document file:///tmp/td-iam.json >/dev/null
fi

if ! aws iam get-role --role-name "$ROLE" >/dev/null 2>&1; then
	echo ">> Creando rol $ROLE"
	cat >/tmp/td-trust.json <<'EOF'
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}
EOF
	aws iam create-role --role-name "$ROLE" --assume-role-policy-document file:///tmp/td-trust.json >/dev/null
fi
aws iam attach-role-policy --role-name "$ROLE" --policy-arn "$POLICY_ARN" >/dev/null 2>&1 || true
# SSM Session Manager: administrar la instancia sin abrir el puerto 22.
aws iam attach-role-policy --role-name "$ROLE" \
	--policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore >/dev/null 2>&1 || true
# Acceso de SOLO LECTURA al bundle de despliegue en S3.
cat >/tmp/td-s3.json <<EOF
{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":["s3:GetObject"],"Resource":"arn:aws:s3:::${DEPLOY_BUCKET}/*"}]}
EOF
aws iam put-role-policy --role-name "$ROLE" --policy-name "${NAME}-deploy-read" \
	--policy-document file:///tmp/td-s3.json >/dev/null

if ! aws iam get-instance-profile --instance-profile-name "$ROLE" >/dev/null 2>&1; then
	echo ">> Creando instance profile $ROLE"
	aws iam create-instance-profile --instance-profile-name "$ROLE" >/dev/null
	aws iam add-role-to-instance-profile --instance-profile-name "$ROLE" --role-name "$ROLE" >/dev/null
fi

# --- 2) Security group (80, 443, 8000; SIN 22, se usa SSM) -------------------
VPC_ID="$(aws ec2 describe-vpcs --filters Name=is-default,Values=true \
	--query 'Vpcs[0].VpcId' --output text)"
SG_ID="$(aws ec2 describe-security-groups --filters Name=group-name,Values=$SG_NAME \
	--query 'SecurityGroups[0].GroupId' --output text 2>/dev/null || echo None)"
if [ "$SG_ID" = "None" ] || [ -z "$SG_ID" ]; then
	echo ">> Creando security group $SG_NAME"
	SG_ID="$(aws ec2 create-security-group --group-name "$SG_NAME" \
		--description "TesisGuard backend" --vpc-id "$VPC_ID" --query GroupId --output text)"
	for p in 80 443 8000; do
		aws ec2 authorize-security-group-ingress --group-id "$SG_ID" \
			--protocol tcp --port "$p" --cidr 0.0.0.0/0 >/dev/null
	done
fi
echo ">> SG: $SG_ID"

# --- 3) Bucket S3 para el bundle de código ----------------------------------
if ! aws s3api head-bucket --bucket "$DEPLOY_BUCKET" >/dev/null 2>&1; then
	echo ">> Creando bucket $DEPLOY_BUCKET"
	aws s3api create-bucket --bucket "$DEPLOY_BUCKET" >/dev/null # us-east-1: sin LocationConstraint
fi

# --- 4) Empaquetar el código y subirlo --------------------------------------
echo ">> Empaquetando código (sin .venv) y subiendo a S3"
BUNDLE=/tmp/td-bundle.tgz
tar -czf "$BUNDLE" -C "$ROOT" \
	--exclude='GrupalBackedSW/.venv' \
	--exclude='GrupalBackedSW/.git' \
	--exclude='*/__pycache__' \
	--exclude='GrupalBackedSW/.pytest_cache' \
	--exclude='GrupalBackedSW/.mypy_cache' \
	--exclude='GrupalBackedSW/.ruff_cache' \
	--exclude='GrupalBackedSW/media' \
	--exclude='deploy/.env' \
	GrupalBackedSW deploy
aws s3 cp "$BUNDLE" "s3://${DEPLOY_BUCKET}/bundle.tgz" >/dev/null

# --- 5) user-data: instala docker, baja el código y levanta (HTTP:8000) ------
cat >/tmp/td-userdata.sh <<EOF
#!/bin/bash
set -xe
exec > /var/log/tesisguard-deploy.log 2>&1
dnf install -y docker unzip
systemctl enable --now docker
# AWS CLI v2
curl -fsSL https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip -o /tmp/awscliv2.zip
unzip -q /tmp/awscliv2.zip -d /tmp && /tmp/aws/install
# Plugin compose v2
mkdir -p /usr/libexec/docker/cli-plugins
curl -fsSL https://github.com/docker/compose/releases/latest/download/docker-compose-linux-x86_64 \
	-o /usr/libexec/docker/cli-plugins/docker-compose
chmod +x /usr/libexec/docker/cli-plugins/docker-compose
# Código
mkdir -p /opt/tesisguard
aws s3 cp s3://${DEPLOY_BUCKET}/bundle.tgz /tmp/bundle.tgz --region us-east-1
tar -xzf /tmp/bundle.tgz -C /opt/tesisguard
cd /opt/tesisguard/deploy
# .env con secretos generados en la instancia
DBPASS=\$(openssl rand -hex 16)
cat > .env <<ENV
APP_NAME=TesisGuard
APP_ENV=production
DEBUG=false
POSTGRES_USER=tesisguard
POSTGRES_PASSWORD=\$DBPASS
POSTGRES_DB=tesisguard
DATABASE_URL=postgresql+psycopg://tesisguard:\$DBPASS@db:5432/tesisguard
JWT_SECRET=\$(openssl rand -hex 32)
JWT_ALGORITHM=HS256
JWT_EXPIRE_MINUTES=30
INTERNAL_API_TOKEN=\$(openssl rand -hex 24)
AWS_PROFILE=
AWS_REGION=us-east-1
ANALYSIS_BACKEND=aws
BIOMETRIC_BACKEND=aws
TEXTRACT_BUCKET=${TEXTRACT_BUCKET}
BEDROCK_EMBEDDINGS_MODEL=amazon.titan-embed-text-v2:0
STRIPE_SECRET_KEY=
STRIPE_WEBHOOK_SECRET=
CORS_ORIGINS=*
FRONTEND_BASE_URL=http://localhost
DOMINIO=localhost
ENV
docker compose -f docker-compose.yml -f docker-compose.http.yml up -d --build db api
EOF

# --- 6) Lanzar la instancia (reusa si ya hay una con el tag) -----------------
EXISTING="$(aws ec2 describe-instances \
	--filters Name=tag:Name,Values=$NAME Name=instance-state-name,Values=running,pending,stopped,stopping \
	--query 'Reservations[0].Instances[0].InstanceId' --output text 2>/dev/null || echo None)"
if [ "$EXISTING" != "None" ] && [ -n "$EXISTING" ]; then
	echo ">> Ya existe una instancia $EXISTING (no se crea otra). Para redeploy: actualiza el bundle y reinicia los contenedores por SSM."
	INSTANCE_ID="$EXISTING"
else
	AMI="$(aws ssm get-parameters \
		--names /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 \
		--query 'Parameters[0].Value' --output text)"
	echo ">> Lanzando $INSTANCE_TYPE (AMI $AMI)"
	# Reintenta: el instance profile recién creado tarda en propagarse.
	for i in 1 2 3 4 5; do
		INSTANCE_ID="$(aws ec2 run-instances \
			--image-id "$AMI" --instance-type "$INSTANCE_TYPE" \
			--iam-instance-profile Name=$ROLE \
			--security-group-ids "$SG_ID" \
			--block-device-mappings 'DeviceName=/dev/xvda,Ebs={VolumeSize=30,VolumeType=gp3}' \
			--user-data file:///tmp/td-userdata.sh \
			--tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$NAME}]" \
			--query 'Instances[0].InstanceId' --output text 2>/tmp/td-run-err)" && break
		echo "   intento $i falló, reintentando en 10s..."; sleep 10
	done
	[ -n "${INSTANCE_ID:-}" ] || { echo "ERROR al lanzar:"; cat /tmp/td-run-err; exit 1; }
fi
echo ">> Instancia: $INSTANCE_ID"

aws ec2 wait instance-running --instance-ids "$INSTANCE_ID"
IP="$(aws ec2 describe-instances --instance-ids "$INSTANCE_ID" \
	--query 'Reservations[0].Instances[0].PublicIpAddress' --output text)"

echo ""
echo "============================================================"
echo " Instancia lanzada: $INSTANCE_ID   IP pública: $IP"
echo " El despliegue corre en la instancia (build ~5-10 min)."
echo " Prueba:   http://$IP:8000/health   ->  {\"status\":\"ok\"}"
echo " Log del despliegue (por SSM):"
echo "   aws ssm start-session --target $INSTANCE_ID   # o:"
echo "   aws ssm send-command --instance-ids $INSTANCE_ID --document-name AWS-RunShellScript --parameters 'commands=[\"tail -n 50 /var/log/tesisguard-deploy.log\"]'"
echo "============================================================"
