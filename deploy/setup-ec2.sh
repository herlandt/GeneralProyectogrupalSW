#!/usr/bin/env bash
# Instala Docker + plugin de Compose en la EC2 (Amazon Linux 2023 o Ubuntu).
# Uso:  bash setup-ec2.sh   (luego cierra y reabre la sesión SSH)
set -euo pipefail

echo ">> Instalando Docker..."
if command -v dnf >/dev/null 2>&1; then
	# Amazon Linux 2023 / Fedora
	sudo dnf install -y docker
elif command -v apt-get >/dev/null 2>&1; then
	# Ubuntu / Debian
	sudo apt-get update
	sudo apt-get install -y docker.io
else
	echo "Distribución no reconocida. Instala Docker manualmente." >&2
	exit 1
fi

sudo systemctl enable --now docker

# Plugin de Compose v2 ('docker compose ...') si no vino con el paquete.
if ! docker compose version >/dev/null 2>&1; then
	echo ">> Instalando el plugin docker compose v2..."
	sudo mkdir -p /usr/libexec/docker/cli-plugins
	ARCH="$(uname -m)"
	sudo curl -fsSL \
		"https://github.com/docker/compose/releases/latest/download/docker-compose-linux-${ARCH}" \
		-o /usr/libexec/docker/cli-plugins/docker-compose
	sudo chmod +x /usr/libexec/docker/cli-plugins/docker-compose
fi

# Plugin buildx (lo necesita 'docker compose build'; AL2023 no lo trae).
if ! docker buildx version >/dev/null 2>&1; then
	echo ">> Instalando el plugin buildx..."
	sudo mkdir -p /usr/libexec/docker/cli-plugins
	sudo curl -fsSL \
		"https://github.com/docker/buildx/releases/download/v0.18.0/buildx-v0.18.0.linux-amd64" \
		-o /usr/libexec/docker/cli-plugins/docker-buildx
	sudo chmod +x /usr/libexec/docker/cli-plugins/docker-buildx
fi

# Permite usar docker sin sudo (requiere reabrir la sesión SSH para que aplique).
sudo usermod -aG docker "$USER" || true

echo ""
echo ">> Listo. Versiones:"
docker --version
docker compose version
echo ">> Cierra y vuelve a abrir el SSH para usar 'docker' sin sudo."
