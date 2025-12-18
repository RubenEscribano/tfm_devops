#!/usr/bin/env bash
set -euo pipefail

MYIP=$(curl -s https://checkip.amazonaws.com | tr -d '\n')
export ALLOWED_SSH_CIDRS="[\"${MYIP}/32\"]"
export ALLOWED_RDP_CIDRS="[\"${MYIP}/32\"]"

# Destruye Terraform (instancias finales) y luego el bootstrap (VPC/SGs/key/host).
# Requiere las mismas variables usadas en la creación.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# Carga .env si existe
if [ -f .env ]; then
  # shellcheck disable=SC2046
  export $(grep -v '^#' .env | xargs)
fi

# Si no hay CIDRs definidos, usa tu IP pública actual
if [ -z "${MYIP:-}" ]; then
  MYIP="$(curl -s https://checkip.amazonaws.com || true)"
  MYIP="${MYIP//$'\n'/}"
fi

sanitize_cidr_list() {
  local val="$1"
  if [ -z "$val" ]; then
    val="${MYIP}/32"
  fi
  VAL="$val" python3 - <<'PY'
import json, os, sys
val = os.environ.get("VAL", "").strip()
if not val:
    sys.exit(1)
val = val.strip().strip("[]")
parts = [p.strip(" \"'") for p in val.split(",") if p.strip(" \"'")]
if not parts:
    sys.exit(1)
print(json.dumps(parts))
PY
  if [ $? -ne 0 ]; then
    echo "[\"${MYIP}/32\"]"
  fi
}

export ALLOWED_SSH_CIDRS="$(sanitize_cidr_list "${ALLOWED_SSH_CIDRS:-}")"
export ALLOWED_RDP_CIDRS="$(sanitize_cidr_list "${ALLOWED_RDP_CIDRS:-}")"

# Crea un tfvars temporal para evitar problemas de quoting
TFVARS_FILE=$(mktemp -t destroy-vars.tfvars)
trap 'rm -f "$TFVARS_FILE"' EXIT
cat > "$TFVARS_FILE" <<EOF
allowed_ssh_cidrs = ${ALLOWED_SSH_CIDRS}
allowed_rdp_cidrs = ${ALLOWED_RDP_CIDRS}
EOF

# Destruye el módulo principal si fue aplicado
if [ -d terraform ]; then
  terraform -chdir=terraform init
  terraform -chdir=terraform destroy \
    -auto-approve \
    -var "region=${AWS_REGION}" \
    -var "vpc_id=${VPC_ID:-}" \
    -var "public_subnet_id=${PUBLIC_SUBNET_ID:-}" \
    -var "macos_availability_zone=${MACOS_AZ}" \
    -var "mac_host_id=${MAC_HOST_ID:-}" \
    -var "key_name=${KEY_NAME}" \
    -var "windows_ami_id=${WINDOWS_AMI_ID:-}" \
    -var "macos_ami_id=${MACOS_AMI_ID:-}" \
    -var-file="$TFVARS_FILE"
fi

# Limpieza de AMIs generadas por Packer (si existen ficheros de ID)
cleanup_ami() {
  local ami_id="$1"
  if [ -z "$ami_id" ]; then
    return
  fi
  echo "Eliminando AMI $ami_id y sus snapshots (si existen)..."
  aws ec2 deregister-image --image-id "$ami_id" --region "${AWS_REGION}"
  SNAPSHOTS=$(aws ec2 describe-images --image-ids "$ami_id" --region "${AWS_REGION}" --query 'Images[0].BlockDeviceMappings[].Ebs.SnapshotId' --output text 2>/dev/null || true)
  for snap in $SNAPSHOTS; do
    [ "$snap" = "None" ] && continue
    echo "Borrando snapshot $snap"
    aws ec2 delete-snapshot --snapshot-id "$snap" --region "${AWS_REGION}" || true
  done
}

if [ -f packer/windows_ami_id.txt ]; then
  cleanup_ami "$(cat packer/windows_ami_id.txt)"
fi
if [ -f packer/macos_ami_id.txt ]; then
  cleanup_ami "$(cat packer/macos_ami_id.txt)"
fi

# Destruye el bootstrap (VPC/SGs/key/host)
terraform -chdir=bootstrap init
terraform -chdir=bootstrap destroy \
  -auto-approve \
  -var "region=${AWS_REGION}" \
  -var "vpc_cidr=${BOOTSTRAP_VPC_CIDR:-10.50.0.0/16}" \
  -var "public_subnet_cidr=${BOOTSTRAP_PUBLIC_SUBNET_CIDR:-10.50.1.0/24}" \
  -var "macos_availability_zone=${MACOS_AZ}" \
  -var-file="$TFVARS_FILE" \
  -var "key_name=${KEY_NAME}" \
  -var "public_key_path=${PUBLIC_KEY_PATH}"

rm -f "$TFVARS_FILE"

echo "Destrucción completa."
