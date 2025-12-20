#!/usr/bin/env bash
set -euo pipefail

# Secuencia end-to-end:
# 1) build de imágenes docker (terraform/packer)
# 2) terraform bootstrap apply (VPC/subnet/SG/clave)
# 3) recoger outputs de bootstrap
# 4) packer build de AMI Windows
# 5) terraform apply para lanzar la VM Windows builder
#
# Requisitos:
# - Credenciales AWS disponibles (se montan desde ~/.aws en docker-compose.yml)
# - jq instalado en el host
# - Paths de claves correctos en infra/.ssh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

COMPOSE="docker compose -f docker-compose.yml"

# Cargar variables desde infra/.env si existe
ENV_FILE="$SCRIPT_DIR/../../infra/.env"
if [ -f "$ENV_FILE" ]; then
  echo "==> Cargando variables de $ENV_FILE"
  set -a
  # shellcheck source=/dev/null
  . "$ENV_FILE"
  set +a
fi

# Configuración por defecto (se puede sobrescribir por env)
AWS_REGION="${AWS_REGION:-eu-west-1}"
VPC_CIDR="${VPC_CIDR:-10.50.0.0/16}"
PUBLIC_SUBNET_CIDR="${PUBLIC_SUBNET_CIDR:-10.50.1.0/24}"
MAC_AZ="${MAC_AZ:-${AWS_REGION}a}"
ALLOWED_SSH_CIDRS="${ALLOWED_SSH_CIDRS:-[\"0.0.0.0/0\"]}"
ALLOWED_RDP_CIDRS="${ALLOWED_RDP_CIDRS:-[\"0.0.0.0/0\"]}"
KEY_NAME="${KEY_NAME:-tfm-key}"
PUBLIC_KEY_PATH="${PUBLIC_KEY_PATH:-/workspace/infra/.ssh/id_rsa_packer.pub}"
PRIVATE_KEY_PATH="${PRIVATE_KEY_PATH:-/workspace/infra/.ssh/id_rsa_packer}"
WINRM_PASSWORD="${WINRM_PASSWORD:-ChangeMe!}"
AMI_USERS="${AMI_USERS:-[\"<ACCOUNT_ID>\"]}"

TMP_KEY_DIR="$SCRIPT_DIR/.tmpkeys"
TMP_PACKER_DIR="$SCRIPT_DIR/.tmppacker"
PACKER_PLUGIN_DIR="$SCRIPT_DIR/.packer_plugins"
mkdir -p "$TMP_KEY_DIR" "$TMP_PACKER_DIR"
cleanup_tmp() {
  rm -rf "$TMP_KEY_DIR" "$TMP_PACKER_DIR"
}
trap cleanup_tmp EXIT

PACKER_LOG_PATH="${PACKER_LOG_PATH:-$SCRIPT_DIR/../../infra/packer/packer-windows.log}"
mkdir -p "$(dirname "$PACKER_LOG_PATH")"
date +"[%Y-%m-%d %H:%M:%S] Inicio de run_container" > "$PACKER_LOG_PATH"

expand_path() {
  local p="$1"
  if [ -z "$p" ]; then echo ""; return; fi
  case "$p" in
    "~"*) echo "${p/\~/$HOME}" ;;
    *) echo "$p" ;;
  esac
}

stage_key() {
  local src="$1"; local label="$2"
  local expanded
  expanded="$(expand_path "$src")"
  if [ ! -f "$expanded" ]; then
    echo "No se encontró ${label} en ${expanded}. Coloca la clave en el host o ajusta ${label/ /_}." >&2
    exit 1
  fi
  local dest="$TMP_KEY_DIR/$(basename "$expanded")"
  cp "$expanded" "$dest"
  echo "/workspace/packaging/docker/.tmpkeys/$(basename "$expanded")"
}

tf_list_from_env() {
  python3 - "$1" <<'PY'
import json, sys
raw = sys.argv[1]
if raw is None:
    print("[]")
    raise SystemExit
try:
    val = json.loads(raw)
    if isinstance(val, str):
        val = [val]
    elif not isinstance(val, list):
        val = [str(val)]
    val = [str(x) for x in val]
except Exception:
    raw = raw.strip()
    if raw.startswith("[") and raw.endswith("]"):
        raw = raw[1:-1]
    val = []
    for v in raw.split(","):
        v = v.strip().strip('"').strip("'")
        if v:
            val.append(v)
print("[" + ", ".join(json.dumps(v) for v in val) + "]")
PY
}

ALLOWED_SSH_CIDRS_TF="$(tf_list_from_env "$ALLOWED_SSH_CIDRS")"
ALLOWED_RDP_CIDRS_TF="$(tf_list_from_env "$ALLOWED_RDP_CIDRS")"
AMI_USERS_TF="$(tf_list_from_env "$AMI_USERS")"

PUBLIC_KEY_PATH="$(stage_key "$PUBLIC_KEY_PATH" "clave pública")"
PRIVATE_KEY_PATH="$(stage_key "$PRIVATE_KEY_PATH" "clave privada")"

# Copiar únicamente los artefactos de Packer Windows para evitar conflictos con otras plantillas.
PACKER_SRC_DIR="$SCRIPT_DIR/../../infra/packer"
cp "$PACKER_SRC_DIR/windows.pkr.hcl" "$PACKER_SRC_DIR/windows_user_data.ps1" "$TMP_PACKER_DIR/"
PACKER_WORKDIR=/workspace/packaging/docker/.tmppacker
PACKER_PLUGIN_PATH=/workspace/packaging/docker/.packer_plugins
mkdir -p "$PACKER_PLUGIN_DIR"
WINDOWS_AMI_FILE="$SCRIPT_DIR/../../infra/packer/windows_ami_id.txt"

use_existing_ami() {
  if [ ! -f "$WINDOWS_AMI_FILE" ]; then
    return 1
  fi
  local existing_ami
  existing_ami="$(cat "$WINDOWS_AMI_FILE")"
  if [ -z "$existing_ami" ]; then
    return 1
  fi
  echo "==> Verificando AMI existente: ${existing_ami}"
  if $COMPOSE run --rm --entrypoint "" packer sh -c "aws ec2 describe-images --region ${AWS_REGION} --image-ids ${existing_ami} --query 'Images[0].ImageId' --output text >/dev/null 2>&1"; then
    WINDOWS_AMI_ID="$existing_ami"
    echo "==> AMI existente encontrada: ${WINDOWS_AMI_ID}"
    return 0
  fi
  echo "AMI en ${WINDOWS_AMI_FILE} no válida o no encontrada, se reconstruirá."
  return 1
}

echo "==> Construyendo imágenes docker (terraform/packer)..."
$COMPOSE build

echo "==> Terraform bootstrap apply..."
$COMPOSE run --rm terraform -chdir=/workspace/infra/bootstrap init -input=false
$COMPOSE run --rm terraform -chdir=/workspace/infra/bootstrap apply -auto-approve \
  -var "region=${AWS_REGION}" \
  -var "vpc_cidr=${VPC_CIDR}" \
  -var "public_subnet_cidr=${PUBLIC_SUBNET_CIDR}" \
  -var "macos_availability_zone=${MAC_AZ}" \
  -var "key_name=${KEY_NAME}" \
  -var "public_key_path=${PUBLIC_KEY_PATH}" \
  -var "allowed_ssh_cidrs=${ALLOWED_SSH_CIDRS_TF}" \
  -var "allowed_rdp_cidrs=${ALLOWED_RDP_CIDRS_TF}"

echo "==> Obteniendo outputs de bootstrap..."
BOOTSTRAP_JSON="$($COMPOSE run --rm terraform -chdir=/workspace/infra/bootstrap output -json)"
PUBLIC_SUBNET_ID="$(echo "$BOOTSTRAP_JSON" | jq -r '.public_subnet_id.value')"
VPC_ID="$(echo "$BOOTSTRAP_JSON" | jq -r '.vpc_id.value')"
SG_PACKER_WINDOWS="$(echo "$BOOTSTRAP_JSON" | jq -r '.security_group_packer_windows.value')"
echo "   SUBNET: $PUBLIC_SUBNET_ID"
echo "   VPC   : $VPC_ID"
echo "   SG    : $SG_PACKER_WINDOWS"

cat >"$TMP_PACKER_DIR/windows.auto.pkrvars.hcl" <<EOF
aws_region         = "${AWS_REGION}"
subnet_id          = "${PUBLIC_SUBNET_ID}"
security_group_ids = ["${SG_PACKER_WINDOWS}"]
winrm_password     = "${WINRM_PASSWORD}"
key_name           = "${KEY_NAME}"
private_key_path   = "${PRIVATE_KEY_PATH}"
ami_users          = ${AMI_USERS_TF}
EOF

if [ -n "$USE_EXISTING_AMI" ] && [ -f "$WINDOWS_AMI_FILE" ]; then
  WINDOWS_AMI_ID="$(cat "$WINDOWS_AMI_FILE")"
  if [ -z "$WINDOWS_AMI_ID" ]; then
    echo "USE_EXISTING_AMI está definido pero windows_ami_id.txt está vacío"; exit 1
  fi
  echo "==> Usando AMI existente: ${WINDOWS_AMI_ID}"
else
if ! use_existing_ami; then
  echo "==> Packer build Windows..."
  PACKER_LOG_PATH="${PACKER_LOG_PATH:-$SCRIPT_DIR/../../infra/packer/packer-windows.log}"
  $COMPOSE run --rm --entrypoint "" -w $PACKER_WORKDIR packer sh -c "export PACKER_PLUGIN_PATH=${PACKER_PLUGIN_PATH}; packer init -upgrade ."
  $COMPOSE run --rm --entrypoint "" -w $PACKER_WORKDIR packer sh -c "export PACKER_PLUGIN_PATH=${PACKER_PLUGIN_PATH}; packer validate -var-file=windows.auto.pkrvars.hcl windows.pkr.hcl"
  $COMPOSE run --rm --entrypoint "" -w $PACKER_WORKDIR packer sh -c "export PACKER_PLUGIN_PATH=${PACKER_PLUGIN_PATH}; packer build -machine-readable \
    -var-file=windows.auto.pkrvars.hcl \
    windows.pkr.hcl | tee \"${PACKER_LOG_PATH}\""

  WINDOWS_AMI_ID="$(grep ',artifact,0,id,' "$PACKER_LOG_PATH" | tail -1 | awk -F, '{print $6}' | awk -F: '{print $2}')"
  if [ -z "$WINDOWS_AMI_ID" ]; then
    echo "No se pudo extraer WINDOWS_AMI_ID del output de Packer"; exit 1
  fi
  echo "   AMI Windows: ${WINDOWS_AMI_ID}"
  echo "${WINDOWS_AMI_ID}" > "$WINDOWS_AMI_FILE"
fi
fi

echo "==> Terraform apply (VM Windows builder)..."
$COMPOSE run --rm terraform -chdir=/workspace/infra/terraform init -input=false
$COMPOSE run --rm terraform -chdir=/workspace/infra/terraform apply -auto-approve \
  -var "region=${AWS_REGION}" \
  -var "vpc_id=${VPC_ID}" \
  -var "public_subnet_id=${PUBLIC_SUBNET_ID}" \
  -var "key_name=${KEY_NAME}" \
  -var "windows_ami_id=${WINDOWS_AMI_ID}" \
  -var "windows_admin_password=${WINRM_PASSWORD}" \
  -var "allowed_ssh_cidrs=${ALLOWED_SSH_CIDRS_TF}" \
  -var "allowed_rdp_cidrs=${ALLOWED_RDP_CIDRS_TF}"

echo "==> Listo. La VM Windows debería estar en marcha."
