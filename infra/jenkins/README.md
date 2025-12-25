# Jenkins CI para TFM DevOps

## Pasos manuales al levantar Jenkins

1. **Parametros del pipeline `infra-apply`**  
   En la pestaña “This build is parameterized” marca/añade:
   - `REPO_URL` = `git@bitbucket.org:Pisof/macrospython.git`
   - `REPO_REF` = `master`
   - `PUBLISH_ONLY`= TRUE

2. **Origen del pipeline**  
   El seed ya crea el job con el script inline (no necesitas SCM). Si reconfiguras manualmente, deja “Pipeline script” con el Jenkinsfile del proyecto.

3. **Aprobación de scripts Groovy**  
   Si hay aprobaciones pendientes, ve a “Manage Jenkins → In-process Script Approval” y aprueba los scripts listados. El seed intenta autoaprobar, pero comprueba que no queden pendientes.

4. **Credencial SSH para Bitbucket**  
   Crea la credencial `ssh-bitbucket-key` (SSH Username with private key):
   - ID: `ssh-bitbucket-key`
   - Username: `git`
   - Private Key: pega tu clave privada que tenga acceso al repo.

5. **Credencial Username with password para Artifactory**  
Crear la credencial `artifactory-admin` (Username with password) con el usuario y contraseña de Artifactory:
   - Usuario:
   - Password:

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

## Artifactory local
- Se añadió el contenedor `artifactory` en `infra/containers/docker-compose.yml` (puerto 8081, datos en volumen `artifactory_data`).
- Arranca junto con el resto de servicios con `docker compose up -d` en `infra/containers`.
- El pipeline publica el `.exe` en `http://artifactory:8081/artifactory/generic-local/` usando credencial Jenkins `artifactory-admin` (user/pass).
- El artefacto se copia al workspace del job y se archiva; verifica que el contenedor esté levantado y la credencial exista.

## TODO (pendiente)
- Limpiar referencias a macOS: README/ scripts locales (`run_local.sh`, `destroy_local.sh`) y variables que ya no aplican.
- Endurecer SG de Windows: eliminar regla `windows_all_inbound` y ajustar CIDRs permitidos.
- Automatizar arranque/seed de jobs en Jenkins (Job DSL o script init) para reducir pasos manuales.
- Parametrización del Job de Jenkins para permitir otros repos 
- Retirar el parámetro temporal `PUBLISH_ONLY` cuando ya no sea necesario saltar el build y sólo publicar.
- Automatizar creacion del repo de Artifactory -> solo version PRO
