# Packer - AMIs Windows y macOS para builds Python

Plantillas Packer que generan imágenes listas para compilar ejecutables (Python + PyInstaller) en Windows y macOS sobre AWS.

## Prerrequisitos
- Cuenta AWS con permisos para EC2, AMI y Dedicated Hosts (mac).
- Security group que permita WinRM 5986/RDP 3389 (Windows) o SSH 22 (mac) desde el host que ejecuta Packer.
- Subnet con salida a Internet.
- Para macOS: host dedicado existente y `host_id` accesible en la AZ elegida. Puedes crearlo con `infra/bootstrap`.

## Variables clave
- Comunes: `aws_region`, `subnet_id`, `security_group_ids`, `ami_users`, `volume_size`.
- Windows: `winrm_username`, `winrm_password` (usa `PACKER_WINRM_PASSWORD` en entorno), `instance_type`, `ami_name_prefix`.
- macOS: `host_id`, `instance_type` (mac1.metal o mac2*), `ami_name_prefix`.

## Ejemplos de build
```bash
cd infra/packer

# Windows
PACKER_WINRM_PASSWORD='CambiarEstaPass!' packer build \
  -var 'aws_region=eu-west-1' \
  -var 'subnet_id=subnet-xxxx' \
  -var 'security_group_ids=["sg-winrm"]' \
  -var 'ami_users=["123456789012"]' \
  windows.pkr.hcl

# macOS
packer build \
  -var 'aws_region=eu-west-1' \
  -var 'subnet_id=subnet-xxxx' \
  -var 'security_group_ids=["sg-ssh"]' \
  -var 'host_id=h-xxxxxxxx' \
  -var 'ami_users=["123456789012"]' \
  macos.pkr.hcl
```

Las AMIs resultantes se referencian luego en Terraform mediante `windows_ami_id` y `macos_ami_id`.

También puedes usar los atajos del `Makefile` en `infra/`:
```bash
make packer-windows
make packer-macos
```
