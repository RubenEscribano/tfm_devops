import jenkins.model.*
import com.cloudbees.plugins.credentials.*
import com.cloudbees.plugins.credentials.common.*
import com.cloudbees.plugins.credentials.domains.*
import com.cloudbees.plugins.credentials.impl.*

def jenkins = Jenkins.getInstance()
def domain = Domain.global()
def store = jenkins.getExtensionList('com.cloudbees.plugins.credentials.SystemCredentialsProvider')[0].getStore()

// Artifactory credentials
def artifactoryUsername = 'admin'
def artifactoryPassword = 'password'
def artifactoryCredentialId = 'artifactory-admin'

// Check if credentials already exist
def existingCred = com.cloudbees.plugins.credentials.CredentialsProvider.lookupCredentials(
    com.cloudbees.plugins.credentials.common.StandardUsernamePasswordCredentials.class,
    jenkins,
    null,
    null
).find { it.id == artifactoryCredentialId }

if (existingCred) {
    println("✓ Artifactory credentials '${artifactoryCredentialId}' already exist")
} else {
    def artifactoryCreds = new UsernamePasswordCredentialsImpl(
        CredentialsScope.GLOBAL,
        artifactoryCredentialId,
        'Artifactory Admin Credentials',
        artifactoryUsername,
        artifactoryPassword
    )
    
    store.addCredentials(domain, artifactoryCreds)
    println("✓ Created Artifactory credentials: ${artifactoryCredentialId}")
}

jenkins.save()
