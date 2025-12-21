#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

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

IN_CONTAINER_PUB="/root/.ssh/$(basename "$PUBLIC_KEY_PATH")"
IN_CONTAINER_PRIV="/root/.ssh/$(basename "$PRIVATE_KEY_PATH")"

: "${AWS_REGION:?Define AWS_REGION en infra/.env}"
: "${KEY_NAME:?Define KEY_NAME en infra/.env}"
: "${PUBLIC_KEY_PATH:?Define PUBLIC_KEY_PATH en infra/.env}"
: "${PRIVATE_KEY_PATH:?Define PRIVATE_KEY_PATH en infra/.env}"
: "${ALLOWED_SSH_CIDRS:?Define ALLOWED_SSH_CIDRS en infra/.env (por ejemplo [\"1.2.3.4/32\"])}"
: "${ALLOWED_RDP_CIDRS:?Define ALLOWED_RDP_CIDRS en infra/.env (por ejemplo [\"1.2.3.4/32\"])}"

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

BOOTSTRAP_OUTPUT="$(
  docker run --rm --entrypoint sh -v "$REPO_ROOT":/workspace -w /workspace/infra/bootstrap \
    ${AWS_CONFIG_MOUNT[@]+"${AWS_CONFIG_MOUNT[@]}"} \
    "${AWS_ENV[@]}" "${COMMON_ENV[@]}" \
    "$TERRAFORM_IMAGE" -c "terraform output -json 2>/dev/null || true"
)"

if [ -n "$BOOTSTRAP_OUTPUT" ]; then
  VPC_ID="${VPC_ID:-$(echo "$BOOTSTRAP_OUTPUT" | jq -r '.vpc_id.value')}"
  PUBLIC_SUBNET_ID="${PUBLIC_SUBNET_ID:-$(echo "$BOOTSTRAP_OUTPUT" | jq -r '.public_subnet_id.value')}"
  SECURITY_GROUP_PACKER_WINDOWS="${SECURITY_GROUP_PACKER_WINDOWS:-$(echo "$BOOTSTRAP_OUTPUT" | jq -r '.security_group_packer_windows.value')}"
else
  SECURITY_GROUP_PACKER_WINDOWS="${SECURITY_GROUP_PACKER_WINDOWS:-}"
fi

SG_WINRM="[\"${SECURITY_GROUP_PACKER_WINDOWS:-}\"]"

if [ -z "${VPC_ID:-}" ] || [ -z "${PUBLIC_SUBNET_ID:-}" ]; then
  echo "Faltan VPC_ID o PUBLIC_SUBNET_ID; asegúrate de que el bootstrap se aplicó previamente." >&2
  exit 1
fi

WINDOWS_AMI_ID="${WINDOWS_AMI_ID:-}"
if [ -z "$WINDOWS_AMI_ID" ] && [ -f "$REPO_ROOT/infra/packer/windows_ami_id.txt" ]; then
  WINDOWS_AMI_ID="$(cat "$REPO_ROOT/infra/packer/windows_ami_id.txt")"
fi

fmt_cidr_list() {
  local val="$1"
  # Quita corchetes y comillas existentes
  val="${val#[}"
  val="${val%]}"
  local out=""
  IFS=',' read -ra parts <<< "$val"
  for part in "${parts[@]}"; do
    part="${part//\"/}"
    part="${part//\'/}"
    part="${part// /}"
    [ -z "$part" ] && continue
    out="${out}\"${part}\","
  done
  out="${out%,}"
  echo "[${out}]"
}

ALLOWED_SSH_CIDRS_FMT="$(fmt_cidr_list "${ALLOWED_SSH_CIDRS}")"
ALLOWED_RDP_CIDRS_FMT="$(fmt_cidr_list "${ALLOWED_RDP_CIDRS}")"

TFVARS_FILE="$REPO_ROOT/infra/tmp_destroy.tfvars"
TFVARS_FILE_CONTAINER="/workspace/infra/tmp_destroy.tfvars"
cat > "$TFVARS_FILE" <<EOF
allowed_ssh_cidrs = ${ALLOWED_SSH_CIDRS_FMT}
allowed_rdp_cidrs = ${ALLOWED_RDP_CIDRS_FMT}
EOF
trap 'rm -f "$TFVARS_FILE"' EXIT

echo "[1/3] Terraform destroy del módulo principal (Windows)"
docker run --rm --entrypoint sh -v "$REPO_ROOT":/workspace -w /workspace/infra/terraform \
  ${AWS_CONFIG_MOUNT[@]+"${AWS_CONFIG_MOUNT[@]}"} \
  ${SSH_MOUNT[@]+"${SSH_MOUNT[@]}"} \
  "${AWS_ENV[@]}" \
  -e AWS_REGION \
  -e VPC_ID="$VPC_ID" \
  -e PUBLIC_SUBNET_ID="$PUBLIC_SUBNET_ID" \
  -e MACOS_AZ \
  -e MAC_HOST_ID \
  -e KEY_NAME \
  -e WINDOWS_AMI_ID="${WINDOWS_AMI_ID:-}" \
  -e MACOS_AMI_ID="" \
  "$TERRAFORM_IMAGE" -c "terraform init && terraform destroy -auto-approve \
    -var \"region=${AWS_REGION}\" \
    -var \"vpc_id=${VPC_ID}\" \
    -var \"public_subnet_id=${PUBLIC_SUBNET_ID}\" \
    -var \"macos_availability_zone=${MACOS_AZ}\" \
    -var \"mac_host_id=${MAC_HOST_ID:-}\" \
    -var \"key_name=${KEY_NAME}\" \
    -var \"windows_ami_id=${WINDOWS_AMI_ID:-}\" \
    -var \"macos_ami_id=\" \
    -var-file=\"${TFVARS_FILE_CONTAINER}\""

cleanup_ami() {
  local ami_id="$1"
  [ -z "$ami_id" ] && return
  echo "Eliminando AMI $ami_id y snapshots asociados (si existen)..."
  docker run --rm --entrypoint sh -v "$REPO_ROOT":/workspace \
    ${AWS_CONFIG_MOUNT[@]+"${AWS_CONFIG_MOUNT[@]}"} \
    "${AWS_ENV[@]}" \
    -e AWS_REGION \
    "$TERRAFORM_IMAGE" -c "snaps=\$(aws ec2 describe-images --image-ids \"$ami_id\" --region \"$AWS_REGION\" --query 'Images[0].BlockDeviceMappings[].Ebs.SnapshotId' --output text 2>/dev/null || true); \
      aws ec2 deregister-image --image-id \"$ami_id\" --region \"$AWS_REGION\" || true; \
      for s in \$snaps; do [ \"\$s\" = \"None\" ] && continue; aws ec2 delete-snapshot --snapshot-id \"\$s\" --region \"$AWS_REGION\" || true; done"
}

echo "[2/3] Limpieza de AMIs generadas por Packer"
cleanup_ami "${WINDOWS_AMI_ID:-}"
[ -f "$REPO_ROOT/infra/packer/macos_ami_id.txt" ] && cleanup_ami "$(cat "$REPO_ROOT/infra/packer/macos_ami_id.txt")"

echo "[3/3] Destroy del bootstrap (red/SGs/key/host)"
docker run --rm --entrypoint sh -v "$REPO_ROOT":/workspace -w /workspace/infra/bootstrap \
  ${AWS_CONFIG_MOUNT[@]+"${AWS_CONFIG_MOUNT[@]}"} \
  ${SSH_MOUNT[@]+"${SSH_MOUNT[@]}"} \
  "${AWS_ENV[@]}" "${COMMON_ENV[@]}" \
  -e PUBLIC_KEY_PATH="$PUBLIC_KEY_PATH" \
  "$TERRAFORM_IMAGE" -c "terraform init && terraform destroy -auto-approve \
    -var \"region=${AWS_REGION}\" \
    -var \"vpc_cidr=${BOOTSTRAP_VPC_CIDR:-10.50.0.0/16}\" \
    -var \"public_subnet_cidr=${BOOTSTRAP_PUBLIC_SUBNET_CIDR:-10.50.1.0/24}\" \
    -var \"macos_availability_zone=${MACOS_AZ}\" \
    -var-file=\"${TFVARS_FILE_CONTAINER}\" \
    -var \"key_name=${KEY_NAME}\" \
    -var \"public_key_path=${IN_CONTAINER_PUB}\""

echo "Destrucción completada."
