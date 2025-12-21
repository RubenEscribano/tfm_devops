import jenkins.model.Jenkins
import org.jenkinsci.plugins.workflow.job.WorkflowJob
import org.jenkinsci.plugins.workflow.cps.CpsFlowDefinition

def createPipelineJob(String name, String scriptPath) {
  def j = Jenkins.get()
  def job = j.getItem(name)
  def file = new File("/workspace/${scriptPath}")
  if (!file.exists()) {
    println "Seed: ${scriptPath} no existe, omitiendo creación de job ${name}"
    return
  }
  def script = file.text
  if (job == null) {
    job = j.createProject(WorkflowJob, name)
    println "Seed: creado job ${name}"
  } else {
    println "Seed: actualizando job ${name}"
  }
  job.setDefinition(new CpsFlowDefinition(script, true))
  job.save()
}

createPipelineJob("infra-apply", "infra/jenkins/Jenkinsfile.create")
createPipelineJob("infra-destroy", "infra/jenkins/Jenkinsfile.destroy")
