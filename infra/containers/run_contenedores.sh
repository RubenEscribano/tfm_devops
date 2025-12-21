#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

PACKER_IMAGE="tfm-packer"
TERRAFORM_IMAGE="tfm-terraform"

cd "$REPO_ROOT"

if [ -f infra/.env ]; then
  set -a
  # shellcheck disable=SC1091
  source infra/.env
  set +a
fi

expand_path() {
  local p="${1:-}"
  case "$p" in
    ~/*) echo "${HOME}${p#\~}";;
    ~) echo "${HOME}";;
    *) echo "$p";;
  esac
}

PUBLIC_KEY_PATH="$(expand_path "${PUBLIC_KEY_PATH:-}")"
PRIVATE_KEY_PATH="$(expand_path "${PRIVATE_KEY_PATH:-}")"
export PUBLIC_KEY_PATH PRIVATE_KEY_PATH

# Rutas fijas dentro del contenedor; siempre usamos /root/.ssh con bind de tu ~/.ssh
IN_CONTAINER_PUB="/root/.ssh/id_rsa_packer.pub"
IN_CONTAINER_PRIV="/root/.ssh/id_rsa_packer"

if [ -z "${MYIP:-}" ]; then
  MYIP="$(curl -s https://checkip.amazonaws.com || true)"
  MYIP="${MYIP//$'\n'/}"
fi
ALLOWED_SSH_CIDRS="${ALLOWED_SSH_CIDRS:-[\"${MYIP}/32\"]}"
ALLOWED_RDP_CIDRS="${ALLOWED_RDP_CIDRS:-[\"${MYIP}/32\"]}"

: "${AWS_REGION:?Define AWS_REGION en infra/.env}"
: "${KEY_NAME:?Define KEY_NAME en infra/.env}"
: "${PUBLIC_KEY_PATH:?Define PUBLIC_KEY_PATH en infra/.env}"
: "${PRIVATE_KEY_PATH:?Define PRIVATE_KEY_PATH en infra/.env}"
: "${WINRM_PASSWORD:?Define WINRM_PASSWORD en infra/.env}"

docker build -t "$PACKER_IMAGE" -f "$SCRIPT_DIR/Dockerfile.packer" "$SCRIPT_DIR"
docker build -t "$TERRAFORM_IMAGE" -f "$SCRIPT_DIR/Dockerfile.terraform" "$SCRIPT_DIR"

AWS_ENV=(
  -e AWS_ACCESS_KEY_ID
  -e AWS_SECRET_ACCESS_KEY
  -e AWS_SESSION_TOKEN
  -e AWS_SECURITY_TOKEN
  -e AWS_PROFILE
)

COMMON_ENV=(
  -e AWS_REGION
  -e MACOS_AZ
  -e KEY_NAME
  -e ALLOWED_SSH_CIDRS="${ALLOWED_SSH_CIDRS}"
  -e ALLOWED_RDP_CIDRS="${ALLOWED_RDP_CIDRS}"
)

AWS_CONFIG_MOUNT=()
if [ -d "${HOME}/.aws" ]; then
  AWS_CONFIG_MOUNT=(-v "${HOME}/.aws:/root/.aws:ro")
fi

SSH_MOUNT=()
if [ -d "${HOME}/.ssh" ]; then
  SSH_MOUNT=(-v "${HOME}/.ssh:/root/.ssh:ro")
else
  if [ -f "$PUBLIC_KEY_PATH" ]; then
    SSH_MOUNT+=(-v "$PUBLIC_KEY_PATH":"$IN_CONTAINER_PUB":ro)
  fi
  if [ -f "$PRIVATE_KEY_PATH" ]; then
    SSH_MOUNT+=(-v "$PRIVATE_KEY_PATH":"$IN_CONTAINER_PRIV":ro)
  fi
fi

echo "[1/4] Bootstrap de red/SG/key"
docker run --rm --entrypoint sh -v "$REPO_ROOT":/workspace -w /workspace/infra \
  ${AWS_CONFIG_MOUNT[@]+"${AWS_CONFIG_MOUNT[@]}"} \
  ${SSH_MOUNT[@]+"${SSH_MOUNT[@]}"} \
  "${AWS_ENV[@]}" "${COMMON_ENV[@]}" \
  "$TERRAFORM_IMAGE" -c "make PUBLIC_KEY_PATH=\"$IN_CONTAINER_PUB\" PRIVATE_KEY_PATH=\"$IN_CONTAINER_PRIV\" bootstrap-init && make PUBLIC_KEY_PATH=\"$IN_CONTAINER_PUB\" PRIVATE_KEY_PATH=\"$IN_CONTAINER_PRIV\" bootstrap-apply"

BOOTSTRAP_OUTPUT="$(
  docker run --rm --entrypoint sh -v "$REPO_ROOT":/workspace -w /workspace/infra/bootstrap \
    ${AWS_CONFIG_MOUNT[@]+"${AWS_CONFIG_MOUNT[@]}"} \
    "${AWS_ENV[@]}" "${COMMON_ENV[@]}" \
    "$TERRAFORM_IMAGE" -c "terraform output -json"
)"

if [ -z "$BOOTSTRAP_OUTPUT" ]; then
  echo "No se obtuvieron outputs del bootstrap" >&2
  exit 1
fi

VPC_ID="$(echo "$BOOTSTRAP_OUTPUT" | jq -r '.vpc_id.value')"
PUBLIC_SUBNET_ID="$(echo "$BOOTSTRAP_OUTPUT" | jq -r '.public_subnet_id.value')"
SECURITY_GROUP_PACKER_WINDOWS="$(echo "$BOOTSTRAP_OUTPUT" | jq -r '.security_group_packer_windows.value')"
SECURITY_GROUP_PACKER_MACOS="$(echo "$BOOTSTRAP_OUTPUT" | jq -r '.security_group_packer_macos.value // ""')"

export SUBNET_ID="$PUBLIC_SUBNET_ID"
export SG_WINRM="[\"$SECURITY_GROUP_PACKER_WINDOWS\"]"
export SG_SSH="[\"$SECURITY_GROUP_PACKER_MACOS\"]"
export MAC_HOST_ID=""
export MACOS_AMI_ID=""

echo "VPC_ID=$VPC_ID PUBLIC_SUBNET_ID=$PUBLIC_SUBNET_ID SG_WINRM=$SG_WINRM"

WINDOWS_AMI_ID=""
if [ -f "$REPO_ROOT/infra/packer/windows_ami_id.txt" ]; then
  WINDOWS_AMI_ID="$(cat "$REPO_ROOT/infra/packer/windows_ami_id.txt" | tr -d '[:space:]')"
fi

check_ami_available() {
  local ami_id="$1"
  [ -z "$ami_id" ] && return 1
  docker run --rm --entrypoint sh -v "$REPO_ROOT":/workspace \
    ${AWS_CONFIG_MOUNT[@]+"${AWS_CONFIG_MOUNT[@]}"} \
    "${AWS_ENV[@]}" \
    "$TERRAFORM_IMAGE" -c "aws ec2 describe-images --image-ids \"$ami_id\" --region \"$AWS_REGION\" --query 'Images[0].State' --output text 2>/dev/null" \
    | grep -qx "available"
}

if check_ami_available "$WINDOWS_AMI_ID"; then
  echo "[2/4] Reutilizando AMI Windows existente: $WINDOWS_AMI_ID"
else
  echo "[2/4] Build AMI Windows con Packer (no hay AMI válida previa)"
  docker run --rm --entrypoint sh -v "$REPO_ROOT":/workspace -w /workspace/infra \
    ${AWS_CONFIG_MOUNT[@]+"${AWS_CONFIG_MOUNT[@]}"} \
    ${SSH_MOUNT[@]+"${SSH_MOUNT[@]}"} \
    "${AWS_ENV[@]}" \
    -e AWS_REGION \
    -e SUBNET_ID \
    -e KEY_NAME \
    -e WINRM_PASSWORD \
    -e SG_WINRM \
    -e AMI_USERS="${AMI_USERS:-[]}" \
    "$PACKER_IMAGE" -c "packer init packer/windows.pkr.hcl && make PUBLIC_KEY_PATH=\"$IN_CONTAINER_PUB\" PRIVATE_KEY_PATH=\"$IN_CONTAINER_PRIV\" packer-windows"
  WINDOWS_AMI_ID="$(cat "$REPO_ROOT/infra/packer/windows_ami_id.txt")"
fi

echo "[3/4] Terraform init/plan/apply (solo Windows)"
docker run --rm --entrypoint sh -v "$REPO_ROOT":/workspace -w /workspace/infra \
  ${AWS_CONFIG_MOUNT[@]+"${AWS_CONFIG_MOUNT[@]}"} \
  "${AWS_ENV[@]}" \
  -e AWS_REGION \
  -e VPC_ID="$VPC_ID" \
  -e PUBLIC_SUBNET_ID="$PUBLIC_SUBNET_ID" \
  -e MACOS_AZ \
  -e MAC_HOST_ID \
  -e KEY_NAME \
  -e WINDOWS_AMI_ID="$WINDOWS_AMI_ID" \
  -e WINRM_PASSWORD \
  -e MACOS_AMI_ID \
  -e ALLOWED_SSH_CIDRS="${ALLOWED_SSH_CIDRS}" \
  -e ALLOWED_RDP_CIDRS="${ALLOWED_RDP_CIDRS}" \
  "$TERRAFORM_IMAGE" -c "make terraform-init && make terraform-apply"

WINDOWS_IP="$(
  docker run --rm --entrypoint sh -v "$REPO_ROOT":/workspace -w /workspace/infra/terraform \
    ${AWS_CONFIG_MOUNT[@]+"${AWS_CONFIG_MOUNT[@]}"} \
    "${AWS_ENV[@]}" \
    "$TERRAFORM_IMAGE" -c "terraform output -raw windows_public_ip 2>/dev/null || true"
)"

echo "[4/4] Despliegue completado"
echo "WINDOWS_AMI_ID=$WINDOWS_AMI_ID"
[ -n "$WINDOWS_IP" ] && echo "IP pública Windows: $WINDOWS_IP"
