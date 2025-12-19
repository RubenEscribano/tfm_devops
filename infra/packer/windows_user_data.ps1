<powershell>
Set-ExecutionPolicy Bypass -Scope Process -Force
$pwd = "${winrm_password}"

# Establece la contraseña conocida
net user Administrator "$pwd"

# Configuración WinRM mínima (Basic + HTTPS 5986)
Enable-PSRemoting -Force
Set-Item -Path WSMan:\localhost\Service\Auth\Basic -Value $true
Set-Item -Path WSMan:\localhost\Service\AllowUnencrypted -Value $true
$cert = New-SelfSignedCertificate -DnsName "packer" -CertStoreLocation Cert:\LocalMachine\My
Remove-Item -Path WSMan:\LocalHost\Listener\* -Recurse -Force -ErrorAction SilentlyContinue
New-Item -Path WSMan:\LocalHost\Listener\ -Transport HTTPS -Address * -CertificateThumbPrint $cert.Thumbprint -Force
New-NetFirewallRule -DisplayName "WinRM HTTPS Packer" -Direction Inbound -Protocol TCP -LocalPort 5986 -Action Allow -Profile Any
Restart-Service winrm
</powershell>
