# Contenedores Terraform y Packer

Construye imágenes locales (sin credenciales) para usar desde el repo:

```bash
cd packaging/docker
docker compose build   # crea tfm/terraform:local y tfm/packer:local
```

Ejemplos de ejecución montando el proyecto y credenciales AWS del host:

```bash
# Terraform
docker run --rm -it \
  -v "$(pwd)/../..:/workspace" \
  -v "$HOME/.aws:/home/tfuser/.aws:ro" \
  -e AWS_REGION=eu-west-1 \
  tfm/terraform:local version

# Packer
docker run --rm -it \
  -v "$(pwd)/../..:/workspace" \
  -v "$HOME/.aws:/home/packeruser/.aws:ro" \
  -e AWS_REGION=eu-west-1 \
  tfm/packer:local version
```

Notas:
- Las credenciales no se hornean; se montan en tiempo de ejecución.
- Usa el volumen del repo para que Terraform/Packer vean `infra/`.
- Ajusta la región con `AWS_REGION` y, si usas backend remoto, exporta las vars adicionales (e.g., `AWS_PROFILE`).  
