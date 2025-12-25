import com.cloudbees.jenkins.plugins.awscredentials.AWSCredentialsImpl
import com.cloudbees.plugins.credentials.CredentialsScope
import com.cloudbees.plugins.credentials.SystemCredentialsProvider
import com.cloudbees.plugins.credentials.domains.Domain
import hudson.slaves.EnvironmentVariablesNodeProperty
import hudson.slaves.EnvironmentVariablesNodeProperty.Entry
import hudson.util.Secret
import jenkins.model.Jenkins
import org.jenkinsci.plugins.plaincredentials.impl.StringCredentialsImpl

import java.nio.file.Files
import java.nio.file.Paths

def envPath = Paths.get("/workspace/infra/.env")
if (!Files.exists(envPath)) {
  println "load:env: no se encontró /workspace/infra/.env, omitido"
  return
}

Map<String,String> parsed = [:]
Files.readAllLines(envPath).each { line ->
  def t = line.trim()
  if (!t || t.startsWith("#") || !t.contains("=")) {
    return
  }
  def (k,v) = t.split("=",2)
  parsed[k.trim()] = v.trim()
}

def store = SystemCredentialsProvider.getInstance().getStore()

def ak = parsed["AWS_ACCESS_KEY_ID"]
def sk = parsed["AWS_SECRET_ACCESS_KEY"]
if (ak && sk) {
  def existingAws = SystemCredentialsProvider.getInstance().getCredentials().find {
    it instanceof AWSCredentialsImpl && it.id == "aws-credentials"
  }
  if (existingAws == null) {
    store.addCredentials(Domain.global(), new AWSCredentialsImpl(CredentialsScope.GLOBAL, "aws-credentials", ak, sk, null))
    println "load_env: creada credencial aws-credentials"
  } else {
    println "load_env: credencial aws-credentials ya existe, no se modifica"
  }
}

def winrm = parsed["WINRM_PASSWORD"]
if (winrm) {
  def existingWinrm = SystemCredentialsProvider.getInstance().getCredentials().find {
    it instanceof StringCredentialsImpl && it.id == "winrm-password"
  }
  if (existingWinrm == null) {
    store.addCredentials(Domain.global(), new StringCredentialsImpl(CredentialsScope.GLOBAL, "winrm-password", "WinRM password", Secret.fromString(winrm)))
    println "load_env: creada credencial winrm-password"
  } else {
    println "load_env: credencial winrm-password ya existe, no se modifica"
  }
}

def j = Jenkins.instance
def envProps = j.globalNodeProperties.getAll(EnvironmentVariablesNodeProperty)
EnvironmentVariablesNodeProperty prop
if (envProps.isEmpty()) {
  prop = new EnvironmentVariablesNodeProperty()
  j.globalNodeProperties.add(prop)
} else {
  prop = envProps[0]
}
def envVars = prop.envVars
["AWS_REGION","MACOS_AZ","KEY_NAME","PUBLIC_KEY_PATH","PRIVATE_KEY_PATH"].each { key ->
  def val = parsed[key]
  if (val) {
    envVars.put(key, val)
  }
}
j.save()
println "load_env: variables globales establecidas desde .env"
