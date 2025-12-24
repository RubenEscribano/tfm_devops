import com.cloudbees.plugins.credentials.CredentialsScope
import com.cloudbees.plugins.credentials.domains.Domain
import com.cloudbees.plugins.credentials.impl.BasicSSHUserPrivateKey
import jenkins.model.Jenkins

def keyFile = new File(System.getProperty("user.home"), ".ssh/id_rsa")
def seededFile = new File("/ssh-seed/id_rsa")
def sourceFile = seededFile.exists() ? seededFile : keyFile
if (!sourceFile.exists()) {
  println "Seed SSH: no se encontró /ssh-seed/id_rsa ni ~/.ssh/id_rsa; se omite la creación de credencial ssh-bitbucket-key"
  return
}

def privateKey = sourceFile.text
def id = "ssh-bitbucket-key"
def username = "git"

def j = Jenkins.instance
def store = j.getExtensionList('com.cloudbees.plugins.credentials.SystemCredentialsProvider')[0].getStore()

// Si ya existe, no duplicamos
def existing = store.getCredentials(Domain.global()).find { it.id == id }
if (existing) {
  println "Seed SSH: credencial ${id} ya existe; no se modifica"
  return
}

def cred = new BasicSSHUserPrivateKey(
  CredentialsScope.GLOBAL,
  id,
  username,
  new BasicSSHUserPrivateKey.DirectEntryPrivateKeySource(privateKey),
  "",
  "SSH key for Bitbucket (auto seed)"
)

store.addCredentials(Domain.global(), cred)
println "Seed SSH: creada credencial ${id} desde ~/.ssh/id_rsa"
