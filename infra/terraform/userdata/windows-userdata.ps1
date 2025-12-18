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

# Deja trazas útiles en el log de usuario
$logPath = "C:\install-log.txt"
"[$(Get-Date -Format o)] Instalación de herramientas finalizada" | Out-File -FilePath $logPath -Append
</powershell>
