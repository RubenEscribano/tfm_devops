#!/bin/sh
set -e

# Espera AWS_REGION y packer/windows_ami_id.txt si existe.

AMI_FILE=/workspace/infra/packer/windows_ami_id.txt
[ -f "$AMI_FILE" ] || exit 0
AMI_ID=$(cat "$AMI_FILE")

# Deregistra la AMI y elimina snapshots asociados si existen.
snaps=$(aws ec2 describe-images --image-ids "$AMI_ID" --region "$AWS_REGION" --query 'Images[0].BlockDeviceMappings[].Ebs.SnapshotId' --output text 2>/dev/null || true)
aws ec2 deregister-image --image-id "$AMI_ID" --region "$AWS_REGION" || true
for s in $snaps; do
  [ "$s" = "None" ] && continue
  aws ec2 delete-snapshot --snapshot-id "$s" --region "$AWS_REGION" || true
done
