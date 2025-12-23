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
  description = "Security groups que permiten WinRM (5986) y RDP (3389) desde Packer."
}

variable "winrm_username" {
  type        = string
  description = "Usuario WinRM."
  default     = "Administrator"
}

variable "winrm_password" {
  type        = string
  description = "Password WinRM (se recomienda variable de entorno PACKER_WINRM_PASSWORD)."
  sensitive   = true
}

variable "instance_type" {
  type        = string
  description = "Tipo de instancia para la build."
  default     = "m5.2xlarge"
}

variable "ami_name_prefix" {
  type        = string
  description = "Prefijo del nombre de la AMI."
  default     = "python-windows-builder"
}

variable "ami_users" {
  type        = list(string)
  description = "Cuentas AWS adicionales con permiso de uso de la AMI."
  default     = []
}

variable "key_name" {
  type        = string
  description = "Key pair existente que se asociará a la instancia de build."
}

variable "private_key_path" {
  type        = string
  description = "Ruta a la clave privada del key pair (para acceso/diagnóstico si fuera necesario)."
}

variable "volume_size" {
  type        = number
  description = "Tamaño (GB) del disco raíz."
  default     = 200
}

source "amazon-ebs" "windows" {
  region                      = var.aws_region
  ami_name                    = "${var.ami_name_prefix}-{{timestamp}}"
  ami_description             = "Windows Server con toolchain Python y PyInstaller"
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  security_group_ids          = var.security_group_ids
  ssh_keypair_name            = var.key_name
  ssh_private_key_file        = var.private_key_path
  associate_public_ip_address = true
  communicator                = "winrm"
  winrm_username              = var.winrm_username
  winrm_password              = var.winrm_password
  winrm_use_ssl               = true
  winrm_insecure              = true
  winrm_port                  = 5986
  user_data                   = templatefile("windows_user_data.ps1", {
    winrm_password = var.winrm_password
  })
  ami_users                   = var.ami_users

  source_ami_filter {
    filters = {
      name                = "Windows_Server-2022-English-Full-Base-*"
      architecture        = "x86_64"
      virtualization-type = "hvm"
      root-device-type    = "ebs"
    }
    owners      = ["801119661308"] # Windows AMIs oficiales
    most_recent = true
  }

  launch_block_device_mappings {
    device_name           = "xvda"
    volume_size           = var.volume_size
    volume_type           = "gp3"
    delete_on_termination = true
  }
}

build {
  name    = "windows-python-builder"
  sources = ["source.amazon-ebs.windows"]

  provisioner "powershell" {
    inline = [
      "Set-ExecutionPolicy Bypass -Scope Process -Force",
      "$ErrorActionPreference = 'Stop'",
      "if (-not (Get-Command choco.exe -ErrorAction SilentlyContinue)) { [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12; Invoke-Expression ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1')) }",
      "choco upgrade -y chocolatey",
      "choco install -y git python3 awscli",
      "$env:Path = [System.Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [System.Environment]::GetEnvironmentVariable('Path','User')",
      "python -m pip install --upgrade pip",
      "python -m pip install --upgrade build wheel pyinstaller pywinrm"
    ]
  }
}
