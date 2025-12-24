locals {
  common_tags = merge({
    Project   = var.project
    ManagedBy = "terraform"
  }, var.extra_tags)
}

resource "aws_security_group" "windows" {
  name        = "${var.project}-windows"
  description = "Acceso RDP/WinRM/SSH para la build de Windows"
  vpc_id      = var.vpc_id

  egress {
    description = "Salidas abiertas"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, { Name = "${var.project}-windows-sg" })
}

resource "aws_security_group_rule" "windows_rdp" {
  for_each          = toset(var.allowed_rdp_cidrs)
  type              = "ingress"
  from_port         = 3389
  to_port           = 3389
  protocol          = "tcp"
  cidr_blocks       = [each.key]
  security_group_id = aws_security_group.windows.id
  description       = "Acceso RDP"
}

resource "aws_security_group_rule" "windows_winrm" {
  for_each          = toset(var.allowed_rdp_cidrs)
  type              = "ingress"
  from_port         = 5986
  to_port           = 5986
  protocol          = "tcp"
  cidr_blocks       = [each.key]
  security_group_id = aws_security_group.windows.id
  description       = "WinRM"
}

resource "aws_security_group_rule" "windows_ssh" {
  for_each          = toset(var.allowed_ssh_cidrs)
  type              = "ingress"
  from_port         = 22
  to_port           = 22
  protocol          = "tcp"
  cidr_blocks       = [each.key]
  security_group_id = aws_security_group.windows.id
  description       = "SSH temporal (packer/soporte)"
}

# Regla amplia para permitir todo el tráfico entrante (solo habilitar si se necesita acceso general)
resource "aws_security_group_rule" "windows_all_inbound" {
  type              = "ingress"
  from_port         = 0
  to_port           = 0
  protocol          = "-1"
  cidr_blocks       = ["0.0.0.0/0"]
  security_group_id = aws_security_group.windows.id
  description       = "Todo el trafico entrante"
}

resource "aws_instance" "windows_builder" {
  ami                    = var.windows_ami_id
  instance_type          = var.instance_type_windows
  subnet_id              = var.public_subnet_id
  vpc_security_group_ids = [aws_security_group.windows.id]
  key_name               = var.key_name
  associate_public_ip_address = true
  iam_instance_profile        = var.iam_instance_profile
  disable_api_termination     = false
  get_password_data           = false

  user_data_base64 = base64encode(templatefile("${path.module}/userdata/windows-userdata.ps1", {
    admin_password = var.windows_admin_password
  }))

  root_block_device {
    volume_size = var.root_volume_size_windows
    volume_type = "gp3"
    encrypted   = true
  }

  tags = merge(local.common_tags, { Name = "${var.project}-windows-builder" })
}

## Desactivar Mac
/* resource "aws_instance" "macos_builder" {
  ami                         = var.macos_ami_id
  instance_type               = var.instance_type_macos
  subnet_id                   = var.public_subnet_id
  availability_zone           = var.macos_availability_zone
  vpc_security_group_ids      = [aws_security_group.macos.id]
  key_name                    = var.key_name
  host_id                     = var.mac_host_id != null ? var.mac_host_id : aws_ec2_host.mac_host[0].id
  associate_public_ip_address = true
  iam_instance_profile        = var.iam_instance_profile
  disable_api_termination     = var.enable_termination_protection

  user_data = templatefile("${path.module}/userdata/macos-userdata.sh", {})

  root_block_device {
    volume_size = var.root_volume_size_macos
    volume_type = "gp3"
    encrypted   = true
  }

  tags = merge(local.common_tags, { Name = "${var.project}-macos-builder" })
} */
