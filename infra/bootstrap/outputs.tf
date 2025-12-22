output "vpc_id" {
  description = "VPC creada."
  value       = aws_vpc.this.id
}

output "public_subnet_id" {
  description = "Subnet pública."
  value       = aws_subnet.public.id
}

output "security_group_packer_windows" {
  description = "SG para Packer Windows."
  value       = aws_security_group.packer_windows.id
}

output "key_name" {
  description = "Nombre del key pair creado."
  value       = aws_key_pair.this.key_name
}
