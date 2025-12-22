#!/bin/sh
set -eu

# Espera variables en el entorno: AWS_REGION, VPC_ID, PUBLIC_SUBNET_ID, KEY_NAME,
# WINDOWS_AMI_ID, ALLOWED_SSH_CIDRS, ALLOWED_RDP_CIDRS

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

terraform -chdir=/workspace/infra/terraform init
terraform -chdir=/workspace/infra/terraform destroy -auto-approve \
  -var "region=${AWS_REGION}" \
  -var "vpc_id=${VPC_ID}" \
  -var "public_subnet_id=${PUBLIC_SUBNET_ID}" \
  -var "key_name=${KEY_NAME}" \
  -var "windows_ami_id=${WINDOWS_AMI_ID}" \
  -var-file="$TFVARS"
