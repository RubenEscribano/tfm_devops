import org.jenkinsci.plugins.scriptsecurity.scripts.ScriptApproval

def sa = ScriptApproval.get()
def pending = sa.pendingScripts
if (pending) {
  pending.each { p ->
    sa.approveScript(p.hash)
    println "autoapprove-pending: aprobado script ${p.file} (hash=${p.hash})"
  }
  sa.save()
} else {
  println "autoapprove-pending: no hay scripts pendientes"
}
