<powershell>
Set-ExecutionPolicy Bypass -Scope Process -Force
$log = "C:\user-data.log"
function Write-Log { param($m) $ts = Get-Date -Format o; "$ts $m" | Out-File -FilePath $log -Append }

# Desactiva la generación aleatoria de contraseña (EC2Launch v2 y v1)
try {
  Set-ItemProperty -Path 'HKLM:\SOFTWARE\Amazon\Ec2Launch\Settings' -Name PasswordGeneration -Value 0 -Type DWord -Force
  Write-Log "PasswordGeneration registry desactivado"
} catch { Write-Log "WARN: No se pudo desactivar PasswordGeneration en registro: $_" }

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
  Write-Log "LaunchConfig.json actualizado a DoNothing"
} catch { Write-Log "WARN: No se pudo actualizar LaunchConfig.json: $_" }
}

$agentCfg = "C:\ProgramData\Amazon\EC2Launch\config\agent-config.yml"
if (Test-Path $agentCfg) {
  try {
    $region = try { Invoke-RestMethod -Uri "http://169.254.169.254/latest/meta-data/placement/region" -TimeoutSec 2 } catch { "auto" }
    $pwd = "${winrm_password}"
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
            value: $pwd
"@
    $yaml | Set-Content $agentCfg -Encoding UTF8
    Write-Log "agent-config.yml reescrito con password estático"
  } catch { Write-Log "WARN: No se pudo actualizar agent-config.yml: $_" }
}

# Establece la contraseña conocida
try {
  net user Administrator "${winrm_password}"
  Write-Log "Contraseña de Administrator fijada desde user_data"
} catch { Write-Log "ERROR: No se pudo fijar la contraseña: $_" }

# Configuración WinRM
Enable-PSRemoting -Force
Set-Item -Path WSMan:\localhost\Service\Auth\Basic -Value $true
Set-Item -Path WSMan:\localhost\Service\AllowUnencrypted -Value $true
# Listener HTTPS para WinRM
$cert = New-SelfSignedCertificate -DnsName "packer" -CertStoreLocation Cert:\LocalMachine\My
Remove-Item -Path WSMan:\LocalHost\Listener\* -Recurse -Force -ErrorAction SilentlyContinue
New-Item -Path WSMan:\LocalHost\Listener\ -Transport HTTPS -Address * -CertificateThumbPrint $cert.Thumbprint -Force
New-NetFirewallRule -DisplayName "WinRM HTTPS Packer" -Direction Inbound -Protocol TCP -LocalPort 5986 -Action Allow -Profile Any
Restart-Service winrm
</powershell>
