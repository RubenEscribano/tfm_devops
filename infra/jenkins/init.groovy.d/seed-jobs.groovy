import jenkins.model.Jenkins
import org.jenkinsci.plugins.workflow.job.WorkflowJob
import org.jenkinsci.plugins.workflow.cps.CpsScmFlowDefinition
import hudson.plugins.git.GitSCM
import hudson.plugins.git.UserRemoteConfig
import hudson.plugins.git.BranchSpec
import org.jenkinsci.plugins.scriptsecurity.scripts.ScriptApproval

def createPipelineJob(String name, String scriptPath) {
  def j = Jenkins.get()
  def job = j.getItem(name)

  // Fuerza recreación para evitar definiciones anteriores (sandbox/inline)
  if (job != null) {
    j.getItem(name).delete()
    job = null
    println "Seed: eliminado job previo ${name} para recrearlo limpio"
  }

  def scm = new GitSCM(
    [new UserRemoteConfig('file:///workspace', null, null, null)],
    [new BranchSpec('*/**')], // admite main/master
    false,
    [],
    null,
    null,
    []
  )

  job = j.createProject(WorkflowJob, name)
  def defn = new CpsScmFlowDefinition(scm, scriptPath)
  defn.setSandbox(false)       // evita sandbox y aprobaciones pendientes
  defn.setLightweight(false)   // usa checkout completo para que exista el script
  job.definition = defn
  println "Seed: creado job ${name} desde SCM (${scriptPath})"

  // Autoaprueba el script para evitar pending approvals tras down -v
  try {
    def f = new File("/workspace/${scriptPath}")
    if (f.exists()) {
      def hash = ScriptApproval.hash(f.text)
      def sa = ScriptApproval.get()
      sa.approveScript(hash)
      sa.getPendingScriptApprovals().each { p ->
        sa.approveScript(p.hash)
      }
      sa.save()
      println "Seed: script ${scriptPath} autoaprobado (hash ${hash})"
    } else {
      println "Seed: no se encontró /workspace/${scriptPath} para autoaprobar"
    }
  } catch (Exception e) {
    println "Seed: no se pudo autoaprobar ${scriptPath}: ${e.message}"
  }

  job.save()
}

createPipelineJob("infra-apply", "infra/jenkins/Jenkinsfile.create")
createPipelineJob("infra-destroy", "infra/jenkins/Jenkinsfile.destroy")
