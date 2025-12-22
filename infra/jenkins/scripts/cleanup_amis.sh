#!/bin/sh
set -e

# Espera AWS_REGION. Elimina todas las AMIs propias con nombre python-windows-builder-*.

AMIS=$(aws ec2 describe-images \
  --owners self \
  --filters "Name=name,Values=python-windows-builder-*" \
  --region "$AWS_REGION" \
  --query 'Images[].ImageId' \
  --output text 2>/dev/null || true)

[ -z "$AMIS" ] && exit 0

for ami in $AMIS; do
  snaps=$(aws ec2 describe-images --image-ids "$ami" --region "$AWS_REGION" --query 'Images[0].BlockDeviceMappings[].Ebs.SnapshotId' --output text 2>/dev/null || true)
  aws ec2 deregister-image --image-id "$ami" --region "$AWS_REGION" || true
  for s in $snaps; do
    [ "$s" = "None" ] && continue
    aws ec2 delete-snapshot --snapshot-id "$s" --region "$AWS_REGION" || true
  done
done

# Limpia el ID de AMI guardado en el workspace (compartido con Jenkins)
echo -n '' > /workspace/infra/packer/windows_ami_id.txt || true
