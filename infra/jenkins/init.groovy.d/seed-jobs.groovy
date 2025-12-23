import jenkins.model.Jenkins
import org.jenkinsci.plugins.workflow.job.WorkflowJob
import org.jenkinsci.plugins.workflow.cps.CpsFlowDefinition
import org.jenkinsci.plugins.scriptsecurity.scripts.ScriptApproval
import hudson.model.BuildAuthorizationToken
import hudson.model.ParametersDefinitionProperty
import hudson.model.StringParameterDefinition

def createPipelineJob(String name, String scriptPath, String token) {
  def j = Jenkins.get()
  def job = j.getItem(name)

  // Fuerza recreación para evitar definiciones anteriores (sandbox/inline)
  if (job != null) {
    j.getItem(name).delete()
    job = null
    println "Seed: eliminado job previo ${name} para recrearlo limpio"
  }

  def scriptFile = new File("/workspace/${scriptPath}")
  if (!scriptFile.exists()) {
    println "Seed: no se encontró /workspace/${scriptPath}, no se crea ${name}"
    return
  }

  job = j.createProject(WorkflowJob, name)
  def defn = new CpsFlowDefinition(scriptFile.text, false) // sin sandbox, script inline
  job.definition = defn
  println "Seed: creado job ${name} desde fichero ${scriptPath}"

  if (token?.trim()) {
    job.setAuthToken(BuildAuthorizationToken.create(token))
    println "Seed: configurado token remoto para ${name}"
  }

   // Parametrización visible en la UI (aunque ya estén en el Jenkinsfile)
  def params = [
    new StringParameterDefinition('REPO_URL', 'git@bitbucket.org:Pisof/macrospython.git', 'Repositorio Git a clonar (SSH/HTTPS)'),
    new StringParameterDefinition('REPO_REF', 'master', 'Rama/etiqueta/commit a construir'),
    new StringParameterDefinition('WINDOWS_PUBLIC_IP', '', 'IP de la instancia Windows (solo si SKIP_INFRA=true)'),
    new hudson.model.BooleanParameterDefinition('SKIP_INFRA', false, 'Saltar Bootstrap/Packer/Terraform si ya tienes WINDOWS_PUBLIC_IP')
  ]
   job.addProperty(new ParametersDefinitionProperty(params))

  // Autoaprueba el script para evitar pending approvals tras down -v
  try {
    def hash = ScriptApproval.hash(scriptFile.text)
    def sa = ScriptApproval.get()
    sa.approveScript(hash)
    sa.getPendingScriptApprovals().each { p -> sa.approveScript(p.hash) }
    sa.save()
    println "Seed: script ${scriptPath} autoaprobado (hash ${hash})"
  } catch (Exception e) {
    println "Seed: no se pudo autoaprobar ${scriptPath}: ${e.message}"
  }

  job.save()
}

def tokenApply   = System.getenv('INFRA_APPLY_TOKEN')   ?: 'infra-apply-token'
def tokenDestroy = System.getenv('INFRA_DESTROY_TOKEN') ?: 'infra-destroy-token'

createPipelineJob("infra-apply", "infra/jenkins/Jenkinsfile.create", tokenApply)
createPipelineJob("infra-destroy", "infra/jenkins/Jenkinsfile.destroy", tokenDestroy)
