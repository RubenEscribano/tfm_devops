#!/usr/bin/env bash
set -euo pipefail

# Ejecuta el flujo completo: bootstrap -> Packer -> Terraform.
# Requiere AWS CLI configurada y terraform/packer instalados.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# Limpia variables previas que puedan arrastrar IDs antiguos
unset SUBNET_ID PUBLIC_SUBNET_ID VPC_ID SG_WINRM SG_SSH SECURITY_GROUP_PACKER_WINDOWS SECURITY_GROUP_PACKER_MACOS MAC_HOST_ID HOST_ID WINDOWS_AMI_ID MACOS_AMI_ID

# Carga .env si existe
if [ -f .env ]; then
  # shellcheck disable=SC2046
  export $(grep -v '^#' .env | xargs)
fi

# IP pública para restringir accesos
if [ -z "${MYIP:-}" ]; then
  MYIP="$(curl -s https://checkip.amazonaws.com || true)"
  MYIP="${MYIP//$'\n'/}"
fi
if [ -z "$MYIP" ]; then
  echo "No se pudo obtener la IP pública; define MYIP o ALLOWED_*_CIDRS manualmente"
  exit 1
fi

export ALLOWED_SSH_CIDRS="${ALLOWED_SSH_CIDRS:-[\"${MYIP}/32\"]}"
export ALLOWED_RDP_CIDRS="${ALLOWED_RDP_CIDRS:-[\"${MYIP}/32\"]}"

# Variables mínimas requeridas
: "${AWS_REGION:?Define AWS_REGION}"
: "${MACOS_AZ:?Define MACOS_AZ}"
: "${KEY_NAME:?Define KEY_NAME}"
: "${PUBLIC_KEY_PATH:?Define PUBLIC_KEY_PATH}"
: "${PRIVATE_KEY_PATH:?Define PRIVATE_KEY_PATH}"
: "${WINRM_PASSWORD:?Define WINRM_PASSWORD}"

# 1) Bootstrap red + host dedicado + key + SGs
make bootstrap-init
make bootstrap-apply

# Captura outputs del bootstrap
BOOTSTRAP_OUTPUT=$(terraform -chdir=bootstrap output -json || true)
if [ -z "$BOOTSTRAP_OUTPUT" ]; then
  echo "No hay outputs del bootstrap. Revisa el estado y ejecuta 'make bootstrap-apply' si falló."
  exit 1
fi

eval "$(
  echo "$BOOTSTRAP_OUTPUT" | jq -r '
    to_entries[] |
    select(.value.value != null) |
    "export " + (.key|ascii_upcase) + "=" + (.value.value|@sh)
  '
)"

# Validación de outputs requeridos
if [ -z "${SECURITY_GROUP_PACKER_WINDOWS:-}" ] || [ -z "${PUBLIC_SUBNET_ID:-}" ]; then
  echo "Faltan outputs del bootstrap (SECURITY_GROUP_PACKER_WINDOWS/PUBLIC_SUBNET_ID). Ejecuta 'make bootstrap-apply' primero."
  exit 1
fi

# Usa siempre la subnet/VPC obtenidas del bootstrap (evita valores antiguos)
export SUBNET_ID="$PUBLIC_SUBNET_ID"
export VPC_ID
export PUBLIC_SUBNET_ID
export SG_WINRM="[\"$SECURITY_GROUP_PACKER_WINDOWS\"]" SG_SSH="[\"$SECURITY_GROUP_PACKER_MACOS\"]"
export MAC_HOST_ID="${MAC_HOST_ID:-}"
#export HOST_ID="$MAC_HOST_ID"

echo "Usando SUBNET_ID=$SUBNET_ID"
echo "Usando SG_WINRM=$SG_WINRM"
echo "Usando SG_SSH=$SG_SSH"

# 2) Packer AMIs
make packer-windows
## Desactivar Mac
#make packer-macos

export WINDOWS_AMI_ID
WINDOWS_AMI_ID="$(cat packer/windows_ami_id.txt)"
## Desactivar Mac
export MACOS_AMI_ID=""
#MACOS_AMI_ID="$(cat packer/macos_ami_id.txt)"

# 3) Terraform instancias finales
make terraform-init
make terraform-plan
make terraform-apply

echo "Despliegue completado. WINDOWS_AMI_ID=$WINDOWS_AMI_ID MACOS_AMI_ID=$MACOS_AMI_ID"
echo "Para destruir: make terraform-destroy && make bootstrap-destroy"
