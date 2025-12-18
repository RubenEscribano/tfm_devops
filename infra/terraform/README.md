# Terraform - builders Windows y macOS

Infraestructura para desplegar dos instancias en AWS (una Windows y otra macOS) pensadas para generar ejecutables a partir del proyecto Python.

## Prerrequisitos
- AWS CLI autenticada con permisos para EC2, EC2 Dedicated Hosts y VPC.
- AMIs construidas previamente con Packer (`windows_ami_id` y `macos_ami_id`).
- VPC/Subnet y SGs de acceso. Puedes crearlos automáticamente con `infra/bootstrap` (targets `make bootstrap-*`), que también reserva el host dedicado macOS y crea un key pair.

## Variables mínimas
- `region`: ej. `eu-west-1`.
- `vpc_id`, `public_subnet_id`, `macos_availability_zone` (debe coincidir con el host dedicado).
- `mac_host_id` si ya tienes host; si lo dejas vacío y hay permisos, Terraform creará uno.
- `key_name`: par de claves para SSH/RDP.
- `windows_ami_id` y `macos_ami_id`.
- CIDRs de acceso: `allowed_ssh_cidrs`, `allowed_rdp_cidrs`.

## Uso
```bash
cd infra/terraform
terraform init
terraform plan -var 'region=eu-west-1' \
  -var 'vpc_id=vpc-xxxx' \
  -var 'public_subnet_id=subnet-xxxx' \
  -var 'macos_availability_zone=eu-west-1a' \
  -var 'key_name=mi-key' \
  -var 'windows_ami_id=ami-xxxxx' \
  -var 'macos_ami_id=ami-yyyyy' \
  -var 'allowed_ssh_cidrs=["X.X.X.X/32"]' \
  -var 'allowed_rdp_cidrs=["X.X.X.X/32"]'
terraform apply -auto-approve [...]
```

## Notas
- macOS en AWS requiere host dedicado. El recurso `aws_ec2_host.mac_host` lo solicita automáticamente; revisa costes y libera el host al destruir.
- El script `userdata/` instala Python, PyInstaller y AWS CLI para que las máquinas estén listas para compilar.
- Para obtener la contraseña del administrador de Windows: `aws ec2 get-password-data --instance-id <id> --priv-launch-key <path_key.pem>`.

## Atajo con Makefile
Desde `infra/` puedes usar:
```bash
make packer-windows   # construye AMI Windows (usa WINRM_PASSWORD)
make packer-macos     # construye AMI macOS (requiere HOST_ID)
make terraform-plan
make terraform-apply
make windows-password # obtiene password Administrator
```
Rellena primero `infra/.env` siguiendo `infra/.env.example`.
