<powershell>
# Configura entorno de build Python en Windows
Set-ExecutionPolicy Bypass -Scope Process -Force

# Instala Chocolatey si no existe
if (-not (Get-Command choco.exe -ErrorAction SilentlyContinue)) {
  [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
  Invoke-Expression ((New-Object System.Net.WebClient).DownloadString('https://community.chocolatey.org/install.ps1'))
}

choco upgrade -y chocolatey
choco install -y git python3 awscli pyinstaller

# Ajustes de WinRM para administración remota
Enable-PSRemoting -Force
Set-Item -Path WSMan:\localhost\Service\Auth\Basic -Value $true
Set-Item -Path WSMan:\localhost\Service\AllowUnencrypted -Value $true
# Listener HTTPS para WinRM y regla de firewall
$cert = New-SelfSignedCertificate -DnsName "terraform" -CertStoreLocation Cert:\LocalMachine\My
Remove-Item -Path WSMan:\LocalHost\Listener\* -Recurse -Force -ErrorAction SilentlyContinue
New-Item -Path WSMan:\LocalHost\Listener\ -Transport HTTPS -Address * -CertificateThumbPrint $cert.Thumbprint -Force
New-NetFirewallRule -DisplayName "WinRM HTTPS Terraform" -Direction Inbound -Protocol TCP -LocalPort 5986 -Action Allow -Profile Any
Restart-Service winrm
Restart-Service winrm

# Establece la contraseña de Administrator si se ha pasado en variables de Terraform
$adminPassword = "${admin_password}"
# Evita que EC2Launch regenere la contraseña aleatoria y fuerza la que pasamos
Set-ItemProperty -Path 'HKLM:\SOFTWARE\Amazon\Ec2Launch\Settings' -Name PasswordGeneration -Value 0 -Type DWord -Force
# EC2Launch v2: fuerza a no generar password aleatoria en LaunchConfig.json si existe
$launchConfigPath = "C:\ProgramData\Amazon\EC2-Windows\Launch\Config\LaunchConfig.json"
if (Test-Path $launchConfigPath) {
  try {
    $cfg = Get-Content -Raw -Path $launchConfigPath | ConvertFrom-Json
    if ($cfg.Password) {
      $cfg.Password.Type = "DoNothing"
      if ($cfg.Password.PSObject.Properties.Name -contains "ResetEnabled") { $cfg.Password.ResetEnabled = $false }
    }
    if ($cfg.AdminPasswordType) { $cfg.AdminPasswordType = "DoNothing" }
    $cfg | ConvertTo-Json -Depth 32 | Set-Content -Path $launchConfigPath -Encoding UTF8
  } catch { }
}
# EC2Launch v1: fuerza DoNothing en agent-config.yml si existe
$agentCfg = "C:\ProgramData\Amazon\EC2Launch\config\agent-config.yml"
if (Test-Path $agentCfg) {
  try {
    $region = try { Invoke-RestMethod -Uri "http://169.254.169.254/latest/meta-data/placement/region" -TimeoutSec 2 } catch { "auto" }
    $yaml = @"
version: "1.0"
config:
  - stage: boot
    tasks:
      - task: extendRootPartition
  - stage: preReady
    tasks:
      - task: activateWindows
        inputs:
          activation:
            type: amazon
      - task: setDnsSuffix
        inputs:
          suffixes:
            - $($region).ec2-utilities.amazonaws.com
      - task: setAdminAccount
        inputs:
          password:
            type: static
            value: $adminPassword
"@
    $yaml | Set-Content $agentCfg -Encoding UTF8
  } catch { }
}

if ($adminPassword -and $adminPassword.Trim().Length -gt 0) {
  net user Administrator $adminPassword
}

# Deja trazas útiles en el log de usuario
$logPath = "C:\install-log.txt"
"[$(Get-Date -Format o)] Instalación de herramientas finalizada" | Out-File -FilePath $logPath -Append
</powershell>
