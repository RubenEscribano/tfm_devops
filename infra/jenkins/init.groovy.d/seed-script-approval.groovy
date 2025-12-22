import jenkins.model.Jenkins

def refFile = new File("/usr/share/jenkins/ref/scriptApproval.xml")
def repoFile = new File("/workspace/infra/jenkins/scriptApproval.xml")
def homeFile = new File(Jenkins.instance.rootDir, "scriptApproval.xml")

def source = refFile.exists() ? refFile : repoFile
if (source.exists()) {
  println "seed-script-approval: copiando ${source.absolutePath} al home (forzado)"
  homeFile.bytes = source.bytes
  println "seed-script-approval: contenido copiado:"
  println homeFile.text
  // Mantén una copia en ref para futuras semillas
  try {
    refFile.getParentFile()?.mkdirs()
    refFile.bytes = source.bytes
  } catch (Exception e) {
    println "seed-script-approval: no se pudo escribir en ref: ${e.message}"
  }
} else {
  println "seed-script-approval: no se encontró scriptApproval.xml ni en ref ni en /workspace/infra/jenkins"
}
