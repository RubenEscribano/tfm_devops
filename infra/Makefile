ENV_FILE ?= .env
ifneq ("$(wildcard $(ENV_FILE))","")
include $(ENV_FILE)
export
endif

PACKER_DIR := packer
TF_DIR := terraform

TF_VARS = \
	-var "region=$(AWS_REGION)" \
	-var "vpc_id=$(VPC_ID)" \
	-var "public_subnet_id=$(PUBLIC_SUBNET_ID)" \
	-var "macos_availability_zone=$(MACOS_AZ)" \
	-var "mac_host_id=$(MAC_HOST_ID)" \
	-var "key_name=$(KEY_NAME)" \
	-var "windows_ami_id=$(WINDOWS_AMI_ID)" \
	-var "windows_admin_password=$(WINRM_PASSWORD)" \
	-var "macos_ami_id=$(MACOS_AMI_ID)" \
	-var 'allowed_ssh_cidrs=$(ALLOWED_SSH_CIDRS)' \
	-var 'allowed_rdp_cidrs=$(ALLOWED_RDP_CIDRS)'

.PHONY: bootstrap-init bootstrap-plan bootstrap-apply bootstrap-destroy packer-windows packer-macos terraform-init terraform-plan terraform-apply terraform-destroy windows-password

BOOTSTRAP_VARS = \
	-var "region=$(AWS_REGION)" \
	-var "vpc_cidr=$(BOOTSTRAP_VPC_CIDR)" \
	-var "public_subnet_cidr=$(BOOTSTRAP_PUBLIC_SUBNET_CIDR)" \
	-var "macos_availability_zone=$(MACOS_AZ)" \
	-var 'allowed_ssh_cidrs=$(ALLOWED_SSH_CIDRS)' \
	-var 'allowed_rdp_cidrs=$(ALLOWED_RDP_CIDRS)' \
	-var "key_name=$(KEY_NAME)" \
	-var "public_key_path=$(PUBLIC_KEY_PATH)"

bootstrap-init:
	terraform -chdir=bootstrap init

bootstrap-plan:
	terraform -chdir=bootstrap plan $(BOOTSTRAP_VARS)

bootstrap-apply:
	terraform -chdir=bootstrap apply -auto-approve $(BOOTSTRAP_VARS)

bootstrap-destroy:
	terraform -chdir=bootstrap destroy -auto-approve $(BOOTSTRAP_VARS)

packer-windows:
	@[ -n "$(WINRM_PASSWORD)" ] || (echo "WINRM_PASSWORD requerido"; exit 1)
	mkdir -p packer
	PACKER_LOG=1 PACKER_LOG_PATH=packer/packer-windows.log PACKER_WINRM_PASSWORD="$(WINRM_PASSWORD)" packer build -machine-readable \
		-var "aws_region=$(AWS_REGION)" \
		-var "subnet_id=$(SUBNET_ID)" \
		-var "winrm_password=$(WINRM_PASSWORD)" \
		-var "key_name=$(KEY_NAME)" \
		-var "private_key_path=$(PRIVATE_KEY_PATH)" \
		-var 'security_group_ids=$(SG_WINRM)' \
		-var 'ami_users=$(AMI_USERS)' \
		$(PACKER_DIR)/windows.pkr.hcl
	@[ -f packer/packer-windows.log ] || (echo "No se generó packer/packer-windows.log; revisa el fallo de Packer" && exit 1)
	@WINDOWS_AMI_ID=$$(awk -F, '/artifact,0,id/ {print $$NF}' packer/packer-windows.log | awk -F: '{print $$2}' | tail -1); \
		echo $$WINDOWS_AMI_ID > packer/windows_ami_id.txt; \
		echo "WINDOWS_AMI_ID=$$WINDOWS_AMI_ID"

packer-macos:
	mkdir -p packer
	PACKER_LOG=1 PACKER_LOG_PATH=packer/packer-macos.log packer build -machine-readable \
		-var "aws_region=$(AWS_REGION)" \
		-var "subnet_id=$(SUBNET_ID)" \
		-var 'security_group_ids=$(SG_SSH)' \
		-var "host_id=$(HOST_ID)" \
		-var "key_name=$(KEY_NAME)" \
		-var "private_key_path=$(PRIVATE_KEY_PATH)" \
		-var 'ami_users=$(AMI_USERS)' \
		$(PACKER_DIR)/macos.pkr.hcl
	@[ -f packer/packer-macos.log ] || (echo "No se generó packer/packer-macos.log; revisa el fallo de Packer" && exit 1)
	@MACOS_AMI_ID=$$(awk -F, '/artifact,0,id/ {print $$NF}' packer/packer-macos.log | awk -F: '{print $$2}' | tail -1); \
		echo $$MACOS_AMI_ID > packer/macos_ami_id.txt; \
		echo "MACOS_AMI_ID=$$MACOS_AMI_ID"

terraform-init:
	terraform -chdir=$(TF_DIR) init

terraform-plan:
	terraform -chdir=$(TF_DIR) plan $(TF_VARS)

terraform-apply:
	terraform -chdir=$(TF_DIR) apply -auto-approve $(TF_VARS)

terraform-destroy:
	terraform -chdir=$(TF_DIR) destroy -auto-approve $(TF_VARS)

windows-password:
	@[ -n "$(WINDOWS_INSTANCE_ID)" ] || (echo "WINDOWS_INSTANCE_ID requerido"; exit 1)
	@[ -n "$(PRIVATE_KEY_PATH)" ] || (echo "PRIVATE_KEY_PATH requerido"; exit 1)
	aws ec2 get-password-data --instance-id $(WINDOWS_INSTANCE_ID) --priv-launch-key $(PRIVATE_KEY_PATH)
