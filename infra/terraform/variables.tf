variable "project" {
  description = "Nombre del proyecto para etiquetar recursos."
  type        = string
  default     = "tfm-devops"
}

variable "region" {
  description = "Región AWS."
  type        = string
}

variable "vpc_id" {
  description = "VPC donde desplegar las instancias."
  type        = string
}

variable "public_subnet_id" {
  description = "Subnet pública para las instancias."
  type        = string
}

variable "key_name" {
  description = "Nombre del key pair existente para acceso SSH/RDP."
  type        = string
}

variable "allowed_ssh_cidrs" {
  description = "CIDRs permitidos para SSH."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "allowed_rdp_cidrs" {
  description = "CIDRs permitidos para RDP y WinRM."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "instance_type_windows" {
  description = "Tipo de instancia Windows."
  type        = string
  default     = "m5.2xlarge"
}

variable "instance_type_macos" {
  description = "Tipo de instancia macOS. mac1.metal es el más extendido."
  type        = string
  default     = "mac1.metal"
}

variable "macos_availability_zone" {
  description = "Zona de disponibilidad para el host dedicado de macOS."
  type        = string
}

variable "mac_host_id" {
  description = "Host dedicado macOS existente (si se deja null se creará uno nuevo)."
  type        = string
  default     = null
}

variable "root_volume_size_windows" {
  description = "Tamaño (GB) del volumen raíz Windows."
  type        = number
  default     = 200
}

variable "root_volume_size_macos" {
  description = "Tamaño (GB) del volumen raíz macOS."
  type        = number
  default     = 200
}

variable "windows_ami_id" {
  description = "AMI de Windows generada con Packer."
  type        = string
}

variable "windows_admin_password" {
  description = "Password para la cuenta Administrator en Windows (se aplica en user_data)."
  type        = string
  default     = ""
  sensitive   = true
}

variable "macos_ami_id" {
  description = "AMI de macOS generada con Packer."
  type        = string
}

variable "iam_instance_profile" {
  description = "Perfil IAM opcional para acceso a S3/CodeArtifact/etc."
  type        = string
  default     = null
}

variable "enable_termination_protection" {
  description = "Protege las instancias frente a terminación accidental."
  type        = bool
  default     = true
}

variable "extra_tags" {
  description = "Mapa de etiquetas adicionales."
  type        = map(string)
  default     = {}
}
