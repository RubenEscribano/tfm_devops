param(
    [Parameter(Mandatory = $true)][string]$Repo,
    [Parameter(Mandatory = $true)][string]$Ref,
    [Parameter(Mandatory = $true)][string]$KeyB64,
    [Parameter(Mandatory = $true)][string]$SpecPath
)

$ErrorActionPreference = "Stop"

Write-Output "Decoding SSH key"
$key = [System.Text.Encoding]::ASCII.GetString([Convert]::FromBase64String($KeyB64))
$sshDir = "$env:USERPROFILE\.ssh"
if (-not (Test-Path $sshDir)) {
    Write-Output "Creating $sshDir"
    New-Item -ItemType Directory -Path $sshDir | Out-Null
}
$key | Set-Content -Path "$sshDir\id_rsa" -Encoding ascii

$cfg = @"
Host bitbucket.org
  HostName bitbucket.org
  User git
  IdentityFile $sshDir/id_rsa
  StrictHostKeyChecking no
"@
$cfg | Set-Content -Path "$sshDir\config" -Encoding ascii

if (Test-Path "C:\builder") {
    Write-Output "Removing existing C:\builder"
    Remove-Item "C:\builder" -Recurse -Force
}

Write-Output "Cloning $Repo"
$oldEAP = $ErrorActionPreference
$ErrorActionPreference = "Continue"

git clone $Repo C:\builder
if ($LASTEXITCODE -ne 0) { throw "git clone failed ($LASTEXITCODE)" }

git -C C:\builder fetch --all --tags
if ($LASTEXITCODE -ne 0) { throw "git fetch failed ($LASTEXITCODE)" }

Write-Output "Checking out $Ref"
git -C C:\builder checkout $Ref 2>$null
if ($LASTEXITCODE -ne 0) {
    git -C C:\builder checkout origin/$Ref -b $Ref
}
if ($LASTEXITCODE -ne 0) {
    throw "git checkout failed ($LASTEXITCODE)"
}
$ErrorActionPreference = $oldEAP

Write-Output "Installing dependencies"
python -m pip install --upgrade pip
pip install -r C:\builder\requirements.txt

$specSource = $SpecPath.Trim().Trim('"') -replace '/', '\\'
if (-not (Test-Path -LiteralPath $specSource)) {
    throw "Spec file not found at $specSource"
}
$specTarget = "C:\builder\MacrosPython.spec"
Write-Output "Copying spec to $specTarget (running PyInstaller desde C:\\builder)"
Copy-Item -LiteralPath $specSource -Destination $specTarget -Force

$specFull = $specTarget
$specDir = "C:\builder"
$specFile = Split-Path $specFull -Leaf
Write-Output "Using spec $specFull"
Write-Output "Running PyInstaller with spec $specFile in $specDir"
$logPath = "$specDir\pyinstaller.log"
Push-Location $specDir
$oldEAP = $ErrorActionPreference
$ErrorActionPreference = "Continue"
$pyOut = & pyinstaller $specFile --noconfirm 2>&1 | Tee-Object -FilePath $logPath
$ErrorActionPreference = $oldEAP
$pyExit = $LASTEXITCODE
if ($pyExit -ne 0) {
    Pop-Location
    throw "PyInstaller failed ($pyExit)"
}

Write-Output "PyInstaller output:"
if (-not (Test-Path $logPath)) {
    # Crea log mínimo si tee falló por algún motivo
    "PyInstaller no generó log; salida capturada:" | Out-File -FilePath $logPath -Encoding utf8
    if ($pyOut) { $pyOut | Out-File -FilePath $logPath -Encoding utf8 -Append }
}
Get-Content $logPath
Remove-Item $logPath -Force -ErrorAction SilentlyContinue

$distDir = Join-Path $specDir "dist"
if (Test-Path $distDir) {
    Write-Output "Dist folder contents:"
    Get-ChildItem -Recurse $distDir | Select-Object FullName,Length
} else {
    Pop-Location
    throw "PyInstaller dist folder not found at $distDir"
}
Pop-Location

# Encuentra el ejecutable principal y lo envía en base64 para que Jenkins lo recupere sin comprimir
$exe = Get-ChildItem -Path $distDir -Filter *.exe -File -Recurse | Select-Object -First 1
if (-not $exe) {
    throw "No se encontró ningún .exe en $distDir"
}
$artifactName = $exe.Name
$artifactB64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($exe.FullName))
Write-Output ("ARTIFACT_NAME=" + $artifactName)
Write-Output ("ARTIFACT_B64=" + $artifactB64)

Write-Output "Build finished"
