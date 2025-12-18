output "windows_public_ip" {
  description = "IP pública de la instancia Windows."
  value       = aws_instance.windows_builder.public_ip
}

output "windows_instance_id" {
  description = "ID de la instancia Windows."
  value       = aws_instance.windows_builder.id
}

## Desactivado macOS
# output "macos_public_ip" {
#   description = "IP pública de la instancia macOS."
#   value       = aws_instance.macos_builder.public_ip
# }

# output "macos_host_id" {
#   description = "Host dedicado de macOS (útil para troubleshooting y rotación)."
#   value       = var.mac_host_id != null ? var.mac_host_id : aws_ec2_host.mac_host[0].id
# }
