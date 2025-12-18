variable "project" {
  description = "Nombre del proyecto para etiquetar recursos."
  type        = string
  default     = "tfm-devops"
}

variable "region" {
  description = "Región AWS."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR para la VPC."
  type        = string
  default     = "10.50.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR para la subnet pública."
  type        = string
  default     = "10.50.1.0/24"
}

variable "public_key_path" {
  description = "Ruta al archivo de clave pública para crear el key pair."
  type        = string
}

variable "key_name" {
  description = "Nombre del key pair a crear."
  type        = string
}

variable "macos_availability_zone" {
  description = "AZ donde se reservará el host dedicado macOS."
  type        = string
}

variable "allowed_ssh_cidrs" {
  description = "CIDRs permitidos para SSH."
  type        = list(string)
}

variable "allowed_rdp_cidrs" {
  description = "CIDRs permitidos para RDP/WinRM."
  type        = list(string)
}
