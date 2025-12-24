import jenkins.model.Jenkins
import hudson.model.User
import jenkins.security.ApiTokenProperty

def userId = System.getenv('JENKINS_ADMIN_USER') ?: 'admin'
def apiToken = System.getenv('JENKINS_ADMIN_API_TOKEN')
if (!apiToken) {
  println "seed-admin-api-token: no hay JENKINS_ADMIN_API_TOKEN, se omite"
  return
}

def user = User.get(userId, true)
def prop = user.getProperty(ApiTokenProperty.class)
def store = prop.tokenStore

def existing = store.getTokenList().find { it.plainValue == apiToken || it.name == 'seed-admin-token' }
if (existing) {
  println "seed-admin-api-token: token ya presente para ${userId}"
  return
}

store.addFixedNewToken('seed-admin-token', apiToken)
user.save()
println "seed-admin-api-token: token configurado para ${userId}"
