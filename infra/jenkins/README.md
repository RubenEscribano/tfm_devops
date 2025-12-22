# Jenkins CI para TFM DevOps

## Pasos manuales al levantar Jenkins

1. **Parametros del pipeline `infra-apply`**  
   En la pestaña “This build is parameterized” marca/añade:
   - `REPO_URL` = `git@bitbucket.org:Pisof/macrospython.git`
   - `REPO_REF` = `master`
   - `SKIP_INFRA` = `false` (déjalo en `true` solo si ya tienes `WINDOWS_PUBLIC_IP` y quieres saltar Bootstrap/Packer/Terraform)
   - `WINDOWS_PUBLIC_IP` = `3.252.130.215` (solo si usas `SKIP_INFRA=true`, pon aquí la IP de la instancia Windows ya levantada)

2. **Origen del pipeline**  
   En la sección “Pipeline”, selecciona “Pipeline script from SCM” y apunta a:
   - SCM: Git
   - Repositorio: `file:///workspace`
   - Script Path: `/workspace/infra/jenkins/Jenkinsfile.create`

3. **Aprobación de scripts Groovy**  
   Si hay aprobaciones pendientes, ve a “Manage Jenkins → In-process Script Approval” y aprueba los scripts listados. El seed intenta autoaprobar, pero comprueba que no queden pendientes.

4. **Credencial SSH para Bitbucket**  
   Crea la credencial `ssh-bitbucket-key` (SSH Username with private key):
   - ID: `ssh-bitbucket-key`
   - Username: `git`
   - Private Key: pega tu clave privada que tenga acceso al repo.

## Copiar scriptApproval.xml desde el contenedor

Ejecuta desde tu máquina:
```bash
docker cp tfm-jenkins:/var/jenkins_home/scriptApproval.xml infra/jenkins/scriptApproval.xml
```
Esto extrae el archivo de aprobaciones actuales al proyecto.

## Copiar configuración de jobs desde el contenedor

- Job infra-apply:
```bash
docker cp tfm-jenkins:/var/jenkins_home/jobs/infra-apply/config.xml infra/jenkins/job-infra-apply.xml
```
- Job infra-destroy:
```bash
docker cp tfm-jenkins:/var/jenkins_home/jobs/infra-destroy/config.xml infra/jenkins/job-infra-destroy.xml
```
