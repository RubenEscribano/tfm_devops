# Migración del Pipeline macOS a AWS

## Resumen

El pipeline unificado `infra_apply` (con `BUILD_MACOS=true`) está diseñado para ejecutarse en **agentes Jenkins remotos**. 
- Local: Usa tu máquina macOS como agente (SSH)
- AWS: Reemplaza el agente local con EC2 macOS (SSH)

El Jenkinsfile **no cambia**: solo cambias la configuración del agente en Jenkins.

## Cambios mínimos requeridos

### 1. Configuración local (ahora)
```bash
# Tu Mac como agente Jenkins:
# - Instalar: Java 11+, Python 3, PyInstaller, Git
# - Configurar SSH en Mac (ya está por defecto)
# - Jenkins Master (contenedor) conecta a tu Mac por SSH
# - Agente label: 'macos'
```

### 2. Migrar a AWS (futuro)
```bash
# Reemplazar agente SSH local con EC2 macOS:
# - Provisionar: EC2 macOS (mac2.metal recomendado)
# - Cambiar: Host SSH en Jenkins (de 'localhost' a IP de EC2)
# - Cambiar: SSH key (de ~/.ssh/jenkins_agent a key pair de EC2)
# - Jenkinsfile.create: **SIN CAMBIOS** (solo habilitar BUILD_MACOS=true)
```

## Paso a paso

### Local (desarrollo)
1. Tu Mac: `Manage Nodes → New Node 'macos-local'`
   - Launch: SSH
   - Host: `localhost`
   - Credentials: tu SSH key local
   - Label: `macos`

2. Pipeline: ejecutar `infra_apply` con `BUILD_MACOS=true`
   - Build corre en tu Mac (agente SSH)
   - Jenkins master orquesta desde contenedor

### AWS (producción)
1. Lanzar EC2 macOS
2. En Jenkins: editar nodo `macos-local`
   - Host: `<EC2_IP>` (cambiar)
   - Credentials: EC2 key pair (cambiar)
   - El resto: **igual**

3. Pipeline: ejecutar `infra_apply` con `BUILD_MACOS=true`
   - Build corre en EC2 macOS
   - Mismo Jenkinsfile, sin cambios

## Checklist de migración

- [ ] Lanzar EC2 macOS (mac2.metal recomendado)
- [ ] Instalar Java 11+ en EC2
- [ ] Descargar `agent.jar` de Jenkins Master
- [ ] Crear nuevo Node "macos-build" en Jenkins
- [ ] Configurar SSH agent con key pair EC2
- [ ] Ejecutar script de dependencias en EC2
- [ ] Ejecutar `infra_apply` con `BUILD_MACOS=true` y `BUILD_WINDOWS=false`
- [ ] Prueba: ejecutar pipeline con `PUBLISH_ONLY=false`
- [ ] Verificar artefacto en Artifactory

## Costos AWS estimados

- **mac1.metal** (Intel): ~$1.083/h
- **mac2.metal** (M1): ~$1.615/h
- **Storage**: 100 GB = ~$5/mes

> Recomendación: Usar reserved instances o spot si es long-running.

## Troubleshooting

| Problema | Solución |
|----------|----------|
| Agent no conecta | Verificar SSH key, SG (puerto 22), Java en EC2 |
| Build falla con "PyInstaller not found" | Ejecutar: `python3 -m pip install pyinstaller` en EC2 |
| Artefacto no se publica | Verificar credenciales `artifactory-admin`, conectividad a Artifactory |
| App corrupto | Verificar SDK macOS en EC2: `xcode-select --install` |

## Notas finales

- El pipeline es **100% portable**: mismo Jenkinsfile, cualquier agente macOS
- Puedes seguir compilando localmente con `PUBLISH_ONLY=false` para testing
- AWS solo se necesita para CI/CD automatizado y builds paralelos con Windows
