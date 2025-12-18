<powershell>
Set-ExecutionPolicy Bypass -Scope Process -Force
net user Administrator "{{user `winrm_password`}}" 
winrm quickconfig -q
winrm set winrm/config/service @{AllowUnencrypted="true"}
winrm set winrm/config/service/auth @{Basic="true"}
</powershell>
