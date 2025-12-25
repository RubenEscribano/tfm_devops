import jenkins.model.Jenkins
import org.jenkinsci.plugins.scriptsecurity.scripts.ScriptApproval

def approval = ScriptApproval.get()

approval.pendingScripts.each { pending ->
  approval.approveScript(pending.script)  // Cambia 'pending.file' por 'pending.script'
  println "autoapprove_pending: aprobado script ${pending.script.take(50)}..."
}

println "autoapprove_pending: no hay scripts pendientes"
