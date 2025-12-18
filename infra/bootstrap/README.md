# Bootstrap Terraform (red y recursos previos)

Este stack crea lo necesario antes de Packer/Terraform principal:
- VPC + subnet pública + IGW + ruta por defecto.
- Security Groups para Packer (WinRM/RDP/SSH y SSH).
- Key pair a partir de tu clave pública.
- Host dedicado macOS (reutilizable por Packer y por las instancias finales).

## Variables mínimas
- `region`: ej. `eu-west-1`.
- `vpc_cidr`, `public_subnet_cidr`: rangos internos (por defecto 10.50.0.0/16 y 10.50.1.0/24).
- `macos_availability_zone`: AZ donde quieres el host mac (ej. `eu-west-1a`).
- `allowed_ssh_cidrs`, `allowed_rdp_cidrs`: CIDRs que permiten acceso desde tu IP/CI.
- `key_name`: nombre del key pair a crear.
- `public_key_path`: ruta a tu clave pública (ej. `~/.ssh/id_rsa.pub`).

## Uso
```bash
cd infra/bootstrap
terraform init
terraform plan \
  -var "region=eu-west-1" \
  -var "macos_availability_zone=eu-west-1a" \
  -var 'allowed_ssh_cidrs=["X.X.X.X/32"]' \
  -var 'allowed_rdp_cidrs=["X.X.X.X/32"]' \
  -var "key_name=tfm-key" \
  -var "public_key_path=~/.ssh/id_rsa.pub"
terraform apply -auto-approve [...]
```

## Outputs a usar después
- `vpc_id`, `public_subnet_id`
- `security_group_packer_windows`, `security_group_packer_macos`
- `key_name`
- `mac_host_id`

Pega estos valores en `infra/.env` (VPC/SUBNET/SGs/KEY/HOST_ID) para correr Packer y el Terraform principal. Cuando acabes, destruye con `terraform destroy` para liberar el host dedicado y la red.
