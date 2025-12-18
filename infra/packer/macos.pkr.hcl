packer {
  required_version = ">= 1.8.0"

  required_plugins {
    amazon = {
      source  = "github.com/hashicorp/amazon"
      version = ">= 1.2.0"
    }
  }
}

variable "aws_region" {
  type        = string
  description = "Región AWS."
  default     = "eu-west-1"
}

variable "subnet_id" {
  type        = string
  description = "Subnet con salida a Internet para la build."
}

variable "security_group_ids" {
  type        = list(string)
  description = "Security groups que permiten SSH desde Packer."
}

variable "ami_users" {
  type        = list(string)
  description = "Cuentas AWS adicionales con permiso de uso de la AMI."
  default     = []
}

variable "ami_name_prefix" {
  type        = string
  description = "Prefijo del nombre de la AMI."
  default     = "python-macos-builder"
}

variable "instance_type" {
  type        = string
  description = "Tipo de instancia mac (mac1.metal o mac2...)."
  default     = "mac1.metal"
}

variable "host_id" {
  type        = string
  description = "Host dedicado existente para macOS (obligatorio en AWS mac)."
}

variable "volume_size" {
  type        = number
  description = "Tamaño (GB) del disco raíz."
  default     = 200
}

variable "key_name" {
  type        = string
  description = "Key pair existente que se asociará a la instancia de build."
}

variable "private_key_path" {
  type        = string
  description = "Ruta a la clave privada del key pair."
}

source "amazon-ec2" "macos" {
  region                      = var.aws_region
  ami_name                    = "${var.ami_name_prefix}-{{timestamp}}"
  ami_description             = "macOS con toolchain Python y PyInstaller"
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  security_group_ids          = var.security_group_ids
  associate_public_ip_address = true
  communicator                = "ssh"
  ssh_username                = "ec2-user"
  ssh_keypair_name            = var.key_name
  ssh_private_key_file        = var.private_key_path
  host_id                     = var.host_id
  ami_users                   = var.ami_users

  source_ami_filter {
    filters = {
      name                = "amzn-ec2-macos-13*"
      architecture        = "arm64"
      virtualization-type = "hvm"
      root-device-type    = "ebs"
    }
    owners      = ["amazon"]
    most_recent = true
  }

  launch_block_device_mappings {
    device_name           = "/dev/sda1"
    volume_size           = var.volume_size
    volume_type           = "gp3"
    delete_on_termination = true
  }
}

build {
  name    = "macos-python-builder"
  sources = ["source.amazon-ec2.macos"]

  provisioner "shell" {
    inline = [
      "set -euo pipefail",
      "if ! command -v brew >/dev/null 2>&1; then /bin/bash -c \"$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\"; echo 'eval \"$(/opt/homebrew/bin/brew shellenv)\"' >> /Users/ec2-user/.zprofile; eval \"$(/opt/homebrew/bin/brew shellenv)\"; fi",
      "brew update",
      "brew install python@3 git awscli pyinstaller || true",
      "python3 -m pip install --upgrade pip build wheel",
      "echo \"Provisioning finalizado $(date -Is)\""
    ]
  }
}
