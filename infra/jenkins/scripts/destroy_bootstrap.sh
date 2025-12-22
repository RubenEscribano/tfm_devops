#!/bin/sh
set -eu

# Espera variables en el entorno: AWS_REGION, BOOTSTRAP_VPC_CIDR, BOOTSTRAP_PUBLIC_SUBNET_CIDR,
# KEY_NAME, PUBLIC_KEY_PATH, ALLOWED_SSH_CIDRS, ALLOWED_RDP_CIDRS

fmt_cidrs() {
  val="${1:-}"
  val="${val#[}"
  val="${val%]}"
  out=""
  oldIFS="$IFS"
  IFS=','; set -- $val; IFS="$oldIFS"
  for p in "$@"; do
    p="${p//\"/}"
    p="${p//\'/}"
    p="${p// /}"
    [ -z "$p" ] && continue
    out="${out}\"${p}\","
  done
  out="${out%,}"
  [ -n "$out" ] && printf '[%s]\n' "$out" || printf '[]\n'
}

TFVARS=/workspace/infra/tmp_allowed.tfvars
printf 'allowed_ssh_cidrs = %s\nallowed_rdp_cidrs = %s\n' "$(fmt_cidrs "$ALLOWED_SSH_CIDRS")" "$(fmt_cidrs "$ALLOWED_RDP_CIDRS")" > "$TFVARS"

terraform -chdir=/workspace/infra/bootstrap init
terraform -chdir=/workspace/infra/bootstrap destroy -auto-approve \
  -var "region=${AWS_REGION}" \
  -var "vpc_cidr=${BOOTSTRAP_VPC_CIDR}" \
  -var "public_subnet_cidr=${BOOTSTRAP_PUBLIC_SUBNET_CIDR}" \
  -var "key_name=${KEY_NAME}" \
  -var "public_key_path=${PUBLIC_KEY_PATH}" \
  -var-file="$TFVARS"
