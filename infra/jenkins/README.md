# Jenkins CI para TFM DevOps

## Pasos manuales al levantar Jenkins

1. **Parametros del pipeline `infra-apply`**  
   En la pestaña “This build is parameterized” marca/añade:
   - `REPO_URL` = `git@bitbucket.org:Pisof/macrospython.git`
   - `REPO_REF` = `master`

2. **Origen del pipeline**  
   El seed ya crea el job con el script inline (no necesitas SCM). Si reconfiguras manualmente, deja “Pipeline script” con el Jenkinsfile del proyecto.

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

## TODO (pendiente)
- Añadir almacenamiento/publicación de artefactos (Artifactory/S3/CodeArtifact) y pasos en Jenkinsfile.create.
- Limpiar referencias a macOS: README/ scripts locales (`run_local.sh`, `destroy_local.sh`) y variables que ya no aplican.
- Endurecer SG de Windows: eliminar regla `windows_all_inbound` y ajustar CIDRs permitidos.
- Dejar de versionar estados/outputs sensibles; documentar regeneración (`terraform_out.json`, `bootstrap_out.json`, `windows_public_ip.txt`).
- Automatizar arranque/seed de jobs en Jenkins (Job DSL o script init) para reducir pasos manuales.
