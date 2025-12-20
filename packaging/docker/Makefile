SHELL := /bin/sh

COMPOSE := docker compose -f docker-compose.yml

# Parámetros comunes (puedes sobreescribirlos en línea de comandos)
AWS_REGION ?= eu-west-1
VPC_CIDR ?= 10.50.0.0/16
PUBLIC_SUBNET_CIDR ?= 10.50.1.0/24
MAC_AZ ?= $(AWS_REGION)a
ALLOWED_SSH_CIDRS ?= ["0.0.0.0/0"]
ALLOWED_RDP_CIDRS ?= ["0.0.0.0/0"]
KEY_NAME ?= tfm-key
PUBLIC_KEY_PATH ?= /workspace/infra/.ssh/id_rsa_packer.pub

# Packer / Terraform Windows
WINRM_PASSWORD ?= ChangeMe!
SUBNET_ID ?=
SECURITY_GROUP_IDS ?=
AMI_USERS ?= ["<ACCOUNT_ID>"]
WINDOWS_AMI_ID ?=
VPC_ID ?=
PUBLIC_SUBNET_ID ?=

.PHONY: build bootstrap-apply bootstrap-destroy packer-windows tf-apply tf-destroy

build:
	$(COMPOSE) build

bootstrap-apply:
	$(COMPOSE) run --rm terraform -chdir=/workspace/infra/bootstrap apply -auto-approve \
		-var "region=$(AWS_REGION)" \
		-var "vpc_cidr=$(VPC_CIDR)" \
		-var "public_subnet_cidr=$(PUBLIC_SUBNET_CIDR)" \
		-var "macos_availability_zone=$(MAC_AZ)" \
		-var 'allowed_ssh_cidrs=$(ALLOWED_SSH_CIDRS)' \
		-var 'allowed_rdp_cidrs=$(ALLOWED_RDP_CIDRS)' \
		-var "key_name=$(KEY_NAME)" \
		-var "public_key_path=$(PUBLIC_KEY_PATH)"

bootstrap-destroy:
	$(COMPOSE) run --rm terraform -chdir=/workspace/infra/bootstrap destroy -auto-approve \
		-var "region=$(AWS_REGION)" \
		-var "vpc_cidr=$(VPC_CIDR)" \
		-var "public_subnet_cidr=$(PUBLIC_SUBNET_CIDR)" \
		-var "macos_availability_zone=$(MAC_AZ)" \
		-var 'allowed_ssh_cidrs=$(ALLOWED_SSH_CIDRS)' \
		-var 'allowed_rdp_cidrs=$(ALLOWED_RDP_CIDRS)' \
		-var "key_name=$(KEY_NAME)" \
		-var "public_key_path=$(PUBLIC_KEY_PATH)"

packer-windows:
	@[ -n "$(SUBNET_ID)" ] || (echo "SUBNET_ID requerido"; exit 1)
	@[ -n "$(SECURITY_GROUP_IDS)" ] || (echo "SECURITY_GROUP_IDS requerido (lista JSON)"; exit 1)
	$(COMPOSE) run --rm packer build \
		-var "aws_region=$(AWS_REGION)" \
		-var "subnet_id=$(SUBNET_ID)" \
		-var "security_group_ids=$(SECURITY_GROUP_IDS)" \
		-var "winrm_password=$(WINRM_PASSWORD)" \
		-var "key_name=$(KEY_NAME)" \
		-var "private_key_path=/workspace/infra/.ssh/id_rsa_packer" \
		-var "ami_users=$(AMI_USERS)" \
		/workspace/infra/packer/windows.pkr.hcl

tf-apply:
	@[ -n "$(WINDOWS_AMI_ID)" ] || (echo "WINDOWS_AMI_ID requerido"; exit 1)
	@[ -n "$(VPC_ID)" ] || (echo "VPC_ID requerido"; exit 1)
	@[ -n "$(PUBLIC_SUBNET_ID)" ] || (echo "PUBLIC_SUBNET_ID requerido"; exit 1)
	$(COMPOSE) run --rm terraform -chdir=/workspace/infra/terraform apply -auto-approve \
		-var "region=$(AWS_REGION)" \
		-var "vpc_id=$(VPC_ID)" \
		-var "public_subnet_id=$(PUBLIC_SUBNET_ID)" \
		-var "key_name=$(KEY_NAME)" \
		-var "windows_ami_id=$(WINDOWS_AMI_ID)" \
		-var "windows_admin_password=$(WINRM_PASSWORD)" \
		-var 'allowed_ssh_cidrs=$(ALLOWED_SSH_CIDRS)' \
		-var 'allowed_rdp_cidrs=$(ALLOWED_RDP_CIDRS)'

tf-destroy:
	$(COMPOSE) run --rm terraform -chdir=/workspace/infra/terraform destroy -auto-approve \
		-var "region=$(AWS_REGION)" \
		-var "vpc_id=$(VPC_ID)" \
		-var "public_subnet_id=$(PUBLIC_SUBNET_ID)" \
		-var "key_name=$(KEY_NAME)" \
		-var "windows_ami_id=$(WINDOWS_AMI_ID)" \
		-var "windows_admin_password=$(WINRM_PASSWORD)" \
		-var 'allowed_ssh_cidrs=$(ALLOWED_SSH_CIDRS)' \
		-var 'allowed_rdp_cidrs=$(ALLOWED_RDP_CIDRS)'
