# Jenkins CI para TFM DevOps

## Pasos manuales al levantar Jenkins

1. **Parametros del pipeline `infra-apply`**  
   En la pestaña “This build is parameterized” marca/añade:
   - `REPO_URL` = `git@bitbucket.org:Pisof/macrospython.git`
   - `REPO_REF` = `master`
   - `PUBLISH_ONLY` = `false`
   - `BUILD_WINDOWS` = `false`
   - `BUILD_MACOS` = `true`

2. **Aprobación de scripts Groovy**
   Si hay aprobaciones pendientes, ve a “Manage Jenkins → In-process Script Approval” y aprueba los scripts listados. El seed intenta autoaprobar, pero comprueba que no queden pendientes.

3. **Credencial SSH para Bitbucket**
   Crea la credencial `ssh-bitbucket-key` (SSH Username with private key):
   - ID: `ssh-bitbucket-key`
   - Username: `git`
   - Private Key: pega tu clave privada que tenga acceso al repo.

4. **Credencial Username with password para Artifactory**
Crear la credencial `artifactory-admin` (Username with password) con el usuario y contraseña de Artifactory:
   - Usuario: `admin`
   - Password: `password`
   
   **IMPORTANTE:** El repositorio `MacrosPython` debe existir en Artifactory. Créalo manualmente:
   1. Accede a http://localhost:8081 (admin/password)
   2. Administration → Repositories → Add Repository
   3. Local Repository → Generic
   4. Repository Key: `MacrosPython`
   5. Click "Create Local Repository"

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
- El pipeline publica el `.exe` en `http://artifactory:8081/artifactory/MacrosPython/` usando credencial Jenkins `artifactory-admin` (admin/password).
- **IMPORTANTE:** El repositorio `MacrosPython` debe crearse manualmente en la UI de Artifactory (ver punto 5 arriba).
- El artefacto se copia al workspace del job y se archiva; verifica que el contenedor esté levantado, la credencial exista y el repositorio esté creado.

## TODO (pendiente)
- Limpiar referencias a macOS: README/ scripts locales (`run_local.sh`, `destroy_local.sh`) y variables que ya no aplican.
- Endurecer SG de Windows: eliminar regla `windows_all_inbound` y ajustar CIDRs permitidos.
- Automatizar arranque/seed de jobs en Jenkins (Job DSL o script init) para reducir pasos manuales.
- Parametrización del Job de Jenkins para permitir otros repos 
- Retirar el parámetro temporal `PUBLISH_ONLY` cuando ya no sea necesario saltar el build y sólo publicar.
- Automatizar creacion del repo de Artifactory -> solo version PRO

## Pipeline unificado Windows + macOS

El pipeline `infra_apply` ahora soporta compilación paralela de ambas plataformas.

**Arquitectura:**
- Jenkins Master: contenedor Docker (Linux) - `http://localhost:8080`
- Windows Agent: máquina local con acceso a Docker (build de .exe vía Packer/Terraform)
- macOS Agent: tu Mac conectado por SSH (build de .app vía PyInstaller)
- Builds paralelos: ahorra tiempo ejecutando ambos simultáneamente

**Parámetros:**
- `REPO_URL`: repositorio Git a clonar
- `REPO_REF`: rama/tag/commit
- `PUBLISH_ONLY`: saltar compilación y solo publicar artefactos existentes
- `BUILD_WINDOWS`: habilitar compilación Windows (default: false)
- `BUILD_MACOS`: habilitar compilación macOS (default: true)

### Configurar tu Mac como agente Jenkins (pasos)

**Requisitos previos:**
- Activar SSH en tu Mac (Preferencias → Compartir → Inicio de sesión remoto, o `sudo systemsetup -setremotelogin on` con Full Disk Access para la terminal).
- Asegúrate de que el puerto 22 está escuchando: `sudo lsof -nP -iTCP:22 | grep LISTEN`.
- Desde el contenedor Jenkins, el host debe ser alcanzable por IP LAN (ej. `ipconfig getifaddr en0`) o `host.docker.internal`. Usa la que responda a `nc -zv <HOST> 22` ejecutado dentro de `tfm-jenkins`.

1. **Instalar dependencias en tu Mac**
```bash
# Java 11+ (requerido por Jenkins agent)
brew install openjdk@11
export JAVA_HOME=/usr/local/opt/openjdk@11

# Python 3 + herramientas de build
brew install python@3.11 git
python3 -m pip install --upgrade pip setuptools wheel pyinstaller
```

2. **Crear usuario Jenkins en tu Mac** (opcional pero recomendado)
```bash
# Crear usuario local para ejecutar agent
sudo dscl . -create /Users/jenkins
sudo dscl . -create /Users/jenkins UserShell /bin/bash
sudo dscl . -create /Users/jenkins RealName "Jenkins Agent"
sudo dscl . -create /Users/jenkins UniqueID 505
sudo dscl . -create /Users/jenkins PrimaryGroupID 20
mkdir -p /Users/jenkins/.jenkins
sudo chown jenkins:staff /Users/jenkins/.jenkins
```

3. **Generar SSH key para Jenkins** (si no tienes)
```bash
ssh-keygen -t ed25519 -f ~/.ssh/jenkins_agent -N ""
# Resultado: ~/.ssh/jenkins_agent (privada), ~/.ssh/jenkins_agent.pub (pública)
```

4. **Autorizar SSH key en tu Mac**
```bash
# Agregar clave pública al authorized_keys
cat ~/.ssh/jenkins_agent.pub >> ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys
```

5. **En Jenkins (contenedor), crear agente SSH**
   - Navega a: `http://localhost:8080` → Manage Jenkins → Manage Nodes and Clouds
   - Click "New Node"
   - Node name: `macos-local`
   - Type: Permanent Agent
   - Configurar:
     - Remote root directory: `/Users/jenkins/.jenkins`
     - Labels: `macos` (importante: el Jenkinsfile usa `label 'macos'`)
       - Launch method: Launch agents via SSH
       - Host: IP LAN de tu Mac (ej. salida de `ipconfig getifaddr en0`) o `host.docker.internal` si responde al puerto 22 desde el contenedor
     - Credentials: SSH Username with private key
       - Username: `jenkins` (o tu usuario)
       - Private key: contenido de `~/.ssh/jenkins_agent`
     - Port: `22` (SSH)
     - Host Key Verification Strategy: Non-verifying (desarrollo local)

6. **Verificar conexión**
   - Espera a que Jenkins intente conectar
   - En la UI del agente, verifica "Agent successfully connected and online"; si falla por "Connection refused", revisa que SSH esté activo, el host sea accesible desde el contenedor y el firewall permita SSH.

### Ejecutar el pipeline unificado

1. En Jenkins: `infra_apply`
2. Parámetros:
   - `REPO_URL`: `git@bitbucket.org:Pisof/macrospython.git`
   - `REPO_REF`: `master`
   - `PUBLISH_ONLY`: `false` (compilar) o `true` (solo publicar)
   - `BUILD_WINDOWS`: `false` (compilar Windows) o `true` (omitir)
   - `BUILD_MACOS`: `true` (compilar macOS) o `false` (omitir)
3. Builds paralelos:
   - Windows: corre en agente default (Docker host)
   - macOS: corre en agente SSH con label 'macos'

### Salida esperada

- Artefacto Windows: `MacrosPython.exe` (si BUILD_WINDOWS=true)
- Artefacto macOS: `MacrosPython.app.tar.gz` (si BUILD_MACOS=true)
- Ruta Artifactory: `http://artifactory:8081/artifactory/MacrosPython/`
