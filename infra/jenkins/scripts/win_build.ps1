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
Push-Location $specDir
pyinstaller $specFile --noconfirm | Tee-Object -FilePath "$specDir\pyinstaller.log"
if ($LASTEXITCODE -ne 0) {
    Pop-Location
    throw "PyInstaller failed ($LASTEXITCODE)"
}

Write-Output "PyInstaller output:"
if (Test-Path "$specDir\pyinstaller.log") {
    Get-Content "$specDir\pyinstaller.log"
    Remove-Item "$specDir\pyinstaller.log" -Force -ErrorAction SilentlyContinue
} else {
    Write-Warning "PyInstaller log not found"
}

$distDir = Join-Path $specDir "dist"
if (Test-Path $distDir) {
    Write-Output "Dist folder contents:"
    Get-ChildItem -Recurse $distDir | Select-Object FullName,Length
} else {
    Pop-Location
    throw "PyInstaller dist folder not found at $distDir"
}
Pop-Location

Write-Output "Build finished"
