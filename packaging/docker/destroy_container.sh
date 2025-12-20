#!/usr/bin/env bash
set -euo pipefail

# Destruye la infraestructura creada por run_container.sh usando los contenedores de terraform.
# Secuencia:
# 1) terraform destroy del módulo principal (VM Windows)
# 2) terraform destroy del bootstrap (VPC/SGs/key)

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

# Configuración por defecto
AWS_REGION="${AWS_REGION:-eu-west-1}"
MAC_AZ="${MAC_AZ:-${AWS_REGION}a}"
ALLOWED_SSH_CIDRS="${ALLOWED_SSH_CIDRS:-[\"0.0.0.0/0\"]}"
ALLOWED_RDP_CIDRS="${ALLOWED_RDP_CIDRS:-[\"0.0.0.0/0\"]}"
KEY_NAME="${KEY_NAME:-tfm-key}"
PUBLIC_KEY_PATH="${PUBLIC_KEY_PATH:-/workspace/infra/.ssh/id_rsa_packer.pub}"
PRIVATE_KEY_PATH="${PRIVATE_KEY_PATH:-/workspace/infra/.ssh/id_rsa_packer}"
BOOTSTRAP_VPC_CIDR="${BOOTSTRAP_VPC_CIDR:-10.50.0.0/16}"
BOOTSTRAP_PUBLIC_SUBNET_CIDR="${BOOTSTRAP_PUBLIC_SUBNET_CIDR:-10.50.1.0/24}"

TMP_KEY_DIR="$SCRIPT_DIR/.tmpkeys"
mkdir -p "$TMP_KEY_DIR"
cleanup_tmp() {
  rm -rf "$TMP_KEY_DIR"
}
trap cleanup_tmp EXIT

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

PUBLIC_KEY_PATH="$(stage_key "$PUBLIC_KEY_PATH" "clave pública")"
PRIVATE_KEY_PATH="$(stage_key "$PRIVATE_KEY_PATH" "clave privada")"

echo "==> Leyendo outputs del bootstrap..."
BOOTSTRAP_JSON="$($COMPOSE run --rm terraform -chdir=/workspace/infra/bootstrap output -json || true)"
PUBLIC_SUBNET_ID="$(echo "$BOOTSTRAP_JSON" | jq -r '.public_subnet_id.value // empty')"
VPC_ID="$(echo "$BOOTSTRAP_JSON" | jq -r '.vpc_id.value // empty')"
SG_PACKER_WINDOWS="$(echo "$BOOTSTRAP_JSON" | jq -r '.security_group_packer_windows.value // empty')"
echo "   SUBNET: ${PUBLIC_SUBNET_ID:-<desconocido>}"
echo "   VPC   : ${VPC_ID:-<desconocido>}"
echo "   SG    : ${SG_PACKER_WINDOWS:-<desconocido>}"

WINDOWS_AMI_ID_FILE="$SCRIPT_DIR/../../infra/packer/windows_ami_id.txt"
WINDOWS_AMI_ID="${WINDOWS_AMI_ID:-}"
if [ -z "$WINDOWS_AMI_ID" ] && [ -f "$WINDOWS_AMI_ID_FILE" ]; then
  WINDOWS_AMI_ID="$(cat "$WINDOWS_AMI_ID_FILE")"
fi

echo "==> Terraform destroy (VM Windows builder)..."
$COMPOSE run --rm terraform -chdir=/workspace/infra/terraform init -input=false
$COMPOSE run --rm terraform -chdir=/workspace/infra/terraform destroy -auto-approve \
  -var "region=${AWS_REGION}" \
  -var "vpc_id=${VPC_ID}" \
  -var "public_subnet_id=${PUBLIC_SUBNET_ID}" \
  -var "key_name=${KEY_NAME}" \
  -var "windows_ami_id=${WINDOWS_AMI_ID}" \
  -var "windows_admin_password=${WINRM_PASSWORD:-}" \
  -var "allowed_ssh_cidrs=${ALLOWED_SSH_CIDRS_TF}" \
  -var "allowed_rdp_cidrs=${ALLOWED_RDP_CIDRS_TF}"

echo "==> Terraform destroy bootstrap..."
$COMPOSE run --rm terraform -chdir=/workspace/infra/bootstrap init -input=false
$COMPOSE run --rm terraform -chdir=/workspace/infra/bootstrap destroy -auto-approve \
  -var "region=${AWS_REGION}" \
  -var "vpc_cidr=${BOOTSTRAP_VPC_CIDR}" \
  -var "public_subnet_cidr=${BOOTSTRAP_PUBLIC_SUBNET_CIDR}" \
  -var "macos_availability_zone=${MAC_AZ}" \
  -var "key_name=${KEY_NAME}" \
  -var "public_key_path=${PUBLIC_KEY_PATH}" \
  -var "allowed_ssh_cidrs=${ALLOWED_SSH_CIDRS_TF}" \
  -var "allowed_rdp_cidrs=${ALLOWED_RDP_CIDRS_TF}"

cleanup_ami() {
  local ami_id="$1"
  [ -z "$ami_id" ] && return
  echo "==> Deregistrando AMI ${ami_id} y snapshots asociados (si existen)..."
  $COMPOSE run --rm --entrypoint "" packer sh -c "aws ec2 deregister-image --region ${AWS_REGION} --image-id ${ami_id} || true"
  SNAPSHOTS="$($COMPOSE run --rm --entrypoint "" packer sh -c "aws ec2 describe-images --region ${AWS_REGION} --image-ids ${ami_id} --query 'Images[0].BlockDeviceMappings[].Ebs.SnapshotId' --output text 2>/dev/null" || true)"
  for snap in $SNAPSHOTS; do
    [ "$snap" = "None" ] && continue
    echo "   Borrando snapshot $snap"
    $COMPOSE run --rm --entrypoint "" packer sh -c "aws ec2 delete-snapshot --region ${AWS_REGION} --snapshot-id ${snap} || true"
  done
}

cleanup_ami "$WINDOWS_AMI_ID"
[ -f "$WINDOWS_AMI_ID_FILE" ] && rm -f "$WINDOWS_AMI_ID_FILE"

echo "==> Destrucción completa."
