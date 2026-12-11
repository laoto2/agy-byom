$ErrorActionPreference = "Stop"

# One-command installer for agy-byom on Windows (PowerShell).
$RepoDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$BinDir = Join-Path $env:LOCALAPPDATA "agy-byom\bin"
$BinPath = Join-Path $BinDir "agy-byom.exe"
$NewBinPath = Join-Path $BinDir "agy-byom.new.exe"
$OldBinPath = Join-Path $BinDir "agy-byom.exe.old"

if (-not (Get-Command go -ErrorAction SilentlyContinue)) {
    Write-Error "Go 1.26+ is required to build agy-byom from source."
    exit 1
}

$TargetArch = if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") { "arm64" } else { "amd64" }
Write-Host "==> Building agy-byom.exe (windows/$TargetArch)..."
New-Item -ItemType Directory -Force -Path $BinDir | Out-Null
Push-Location $RepoDir
try {
    $env:GOOS = "windows"
    $env:GOARCH = $TargetArch
    & go build -trimpath -ldflags="-s -w" -o $NewBinPath .\cmd\agy-byom
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
} finally {
    Pop-Location
}

if (Test-Path $OldBinPath) { Remove-Item -Force $OldBinPath -ErrorAction SilentlyContinue }
if (Test-Path $BinPath) { Move-Item -Force $BinPath $OldBinPath }
Move-Item -Force $NewBinPath $BinPath
Remove-Item -Force $OldBinPath -ErrorAction SilentlyContinue
Write-Host "Installed binary: $BinPath"

# Add BinDir to User PATH if missing
$UserPath = [Environment]::GetEnvironmentVariable("Path", "User")
if (-not ($UserPath -split ";" | Where-Object { $_ -eq $BinDir })) {
    $NewPath = if ([string]::IsNullOrWhiteSpace($UserPath)) { $BinDir } else { "$UserPath;$BinDir" }
    [Environment]::SetEnvironmentVariable("Path", $NewPath, "User")
    $env:Path = "$env:Path;$BinDir"
    Write-Host "Added $BinDir to User PATH."
}

Write-Host "==> Installing Startup launcher & Antigravity integration..."
& $BinPath install --sync
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "==> Installing Antigravity plugin (BYOM Studio, MCP, Rules, Skill)..."
& $BinPath install-plugin --source (Join-Path $RepoDir "plugin")
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Create Desktop shortcut for Antigravity IDE (BYOM) when Antigravity IDE is installed
$IdeExe = @(
    (Join-Path $env:LOCALAPPDATA "Programs\Antigravity IDE\Antigravity IDE.exe"),
    (Join-Path $env:LOCALAPPDATA "Antigravity IDE\Antigravity IDE.exe"),
    (Join-Path $env:ProgramFiles "Antigravity IDE\Antigravity IDE.exe")
) | Where-Object { Test-Path $_ } | Select-Object -First 1
$IdeVbs = Join-Path $env:APPDATA "agy-byom\launch-antigravity-ide.vbs"
if ($IdeExe -and (Test-Path $IdeVbs)) {
    try {
        $ws = New-Object -ComObject WScript.Shell
        $lnkPath = Join-Path ([Environment]::GetFolderPath("Desktop")) "Antigravity IDE (BYOM).lnk"
        $sc = $ws.CreateShortcut($lnkPath)
        $sc.TargetPath = "$env:SystemRoot\System32\wscript.exe"
        $sc.Arguments = "`"$IdeVbs`""
        $sc.WorkingDirectory = Split-Path -Parent $IdeExe
        $sc.IconLocation = "$IdeExe,0"
        $sc.Description = "Launch Antigravity IDE with agy-byom local gateway"
        $sc.Save()
        Write-Host "Created Desktop shortcut: $lnkPath"
    } catch {
        Write-Host "Note: could not create Desktop shortcut automatically: $_"
    }
}

Write-Host "==> Running diagnostics..."
& $BinPath doctor

Write-Host ""
Write-Host "Ready!"
Write-Host "  1. Close all Antigravity IDE windows and reopen via Desktop shortcut 'Antigravity IDE (BYOM)'"
Write-Host "     (or open http://127.0.0.1:24180/ui/ in any browser)"
Write-Host "  2. In BYOM Studio -> Providers & APIs, paste your Base URL & API key, fetch models, and click Save & Apply."
