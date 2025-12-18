pipeline {
  agent any
  options {
    timestamps()
    ansiColor('xterm')
  }

  parameters {
    string(name: 'AWS_REGION', defaultValue: 'eu-west-1', description: 'Región AWS')
    string(name: 'MACOS_AZ', defaultValue: 'eu-west-1a', description: 'AZ para host mac')
    string(name: 'AMI_USERS', defaultValue: '["123456789012"]', description: 'Cuentas con permiso de uso de las AMIs')
    booleanParam(name: 'APPLY', defaultValue: false, description: 'Aplicar Terraform automáticamente')
    booleanParam(name: 'DESTROY_AT_END', defaultValue: false, description: 'Destruir infraestructura al final')
  }

  environment {
    AWS_REGION = "${params.AWS_REGION}"
  }

  stages {
    stage('Descubrir IP y exportar CIDRs') {
      steps {
        script {
          def ip = sh(script: "curl -s https://checkip.amazonaws.com", returnStdout: true).trim()
          env.ALLOWED_SSH_CIDRS = "[\"${ip}/32\"]"
          env.ALLOWED_RDP_CIDRS = env.ALLOWED_SSH_CIDRS
        }
      }
    }

    stage('Bootstrap red/SG/key/host macOS') {
      steps {
        withCredentials([
          [$class: 'AmazonWebServicesCredentialsBinding', credentialsId: 'aws-credentials']
        ]) {
          sh '''
            set -euo pipefail
            cd infra
            make bootstrap-init
            make bootstrap-apply
          '''
          script {
            def out = sh(script: "cd infra/bootstrap && terraform output -json", returnStdout: true).trim()
            def parsed = new groovy.json.JsonSlurperClassic().parseText(out)
            env.VPC_ID = parsed.vpc_id.value
            env.PUBLIC_SUBNET_ID = parsed.public_subnet_id.value
            env.SG_WINRM = "[\"${parsed.security_group_packer_windows.value}\"]"
            env.SG_SSH = "[\"${parsed.security_group_packer_macos.value}\"]"
            env.KEY_NAME = parsed.key_name.value
            env.MAC_HOST_ID = parsed.mac_host_id.value
            env.SUBNET_ID = env.PUBLIC_SUBNET_ID
          }
        }
      }
    }

    stage('Packer Windows') {
      steps {
        withCredentials([
          [$class: 'AmazonWebServicesCredentialsBinding', credentialsId: 'aws-credentials'],
          string(credentialsId: 'winrm-password', variable: 'WINRM_PASSWORD')
        ]) {
          sh '''
            set -euo pipefail
            cd infra
            make packer-windows
          '''
          script {
            env.WINDOWS_AMI_ID = sh(script: "cat infra/packer/windows_ami_id.txt", returnStdout: true).trim()
          }
        }
      }
    }

    stage('Packer macOS') {
      steps {
        withCredentials([
          [$class: 'AmazonWebServicesCredentialsBinding', credentialsId: 'aws-credentials']
        ]) {
          sh '''
            set -euo pipefail
            cd infra
            make packer-macos
          '''
          script {
            env.MACOS_AMI_ID = sh(script: "cat infra/packer/macos_ami_id.txt", returnStdout: true).trim()
          }
        }
      }
    }

    stage('Terraform Init & Plan') {
      steps {
        withCredentials([
          [$class: 'AmazonWebServicesCredentialsBinding', credentialsId: 'aws-credentials']
        ]) {
          sh '''
            set -euo pipefail
            cd infra
            terraform -chdir=terraform init
            terraform -chdir=terraform plan \
              -var "region=${AWS_REGION}" \
              -var "vpc_id=${VPC_ID}" \
              -var "public_subnet_id=${PUBLIC_SUBNET_ID}" \
              -var "macos_availability_zone=${MACOS_AZ}" \
              -var "mac_host_id=${MAC_HOST_ID}" \
              -var "key_name=${KEY_NAME}" \
              -var "windows_ami_id=${WINDOWS_AMI_ID}" \
              -var "macos_ami_id=${MACOS_AMI_ID}" \
              -var "allowed_ssh_cidrs=${ALLOWED_SSH_CIDRS}" \
              -var "allowed_rdp_cidrs=${ALLOWED_RDP_CIDRS}"
          '''
        }
      }
    }

    stage('Terraform Apply') {
      when { expression { return params.APPLY } }
      steps {
        withCredentials([
          [$class: 'AmazonWebServicesCredentialsBinding', credentialsId: 'aws-credentials']
        ]) {
          sh '''
            set -euo pipefail
            cd infra
            terraform -chdir=terraform apply -auto-approve \
              -var "region=${AWS_REGION}" \
              -var "vpc_id=${VPC_ID}" \
              -var "public_subnet_id=${PUBLIC_SUBNET_ID}" \
              -var "macos_availability_zone=${MACOS_AZ}" \
              -var "mac_host_id=${MAC_HOST_ID}" \
              -var "key_name=${KEY_NAME}" \
              -var "windows_ami_id=${WINDOWS_AMI_ID}" \
              -var "macos_ami_id=${MACOS_AMI_ID}" \
              -var "allowed_ssh_cidrs=${ALLOWED_SSH_CIDRS}" \
              -var "allowed_rdp_cidrs=${ALLOWED_RDP_CIDRS}"
          '''
        }
      }
    }

    stage('Destroy (opcional)') {
      when { expression { return params.DESTROY_AT_END } }
      steps {
        withCredentials([
          [$class: 'AmazonWebServicesCredentialsBinding', credentialsId: 'aws-credentials']
        ]) {
          sh '''
            set -euo pipefail
            cd infra
            terraform -chdir=terraform destroy -auto-approve \
              -var "region=${AWS_REGION}" \
              -var "vpc_id=${VPC_ID}" \
              -var "public_subnet_id=${PUBLIC_SUBNET_ID}" \
              -var "macos_availability_zone=${MACOS_AZ}" \
              -var "mac_host_id=${MAC_HOST_ID}" \
              -var "key_name=${KEY_NAME}" \
              -var "windows_ami_id=${WINDOWS_AMI_ID}" \
              -var "macos_ami_id=${MACOS_AMI_ID}" \
              -var "allowed_ssh_cidrs=${ALLOWED_SSH_CIDRS}" \
              -var "allowed_rdp_cidrs=${ALLOWED_RDP_CIDRS}"
            make -C infra bootstrap-destroy
          '''
        }
      }
    }
  }
}
