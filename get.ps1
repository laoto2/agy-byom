# agy-byom one-liner installer (Windows PowerShell).
#
#   irm https://raw.githubusercontent.com/laoto2/agy-byom/main/get.ps1 | iex
#
# Downloads the latest release binary (no Go needed), installs the background
# service + Antigravity integration (App 2.0 / IDE / CLI), the BYOM Studio
# plugin, and the 'Antigravity IDE (BYOM)' Desktop shortcut.
#
# Env overrides: $env:AGY_BYOM_VERSION (pin a tag, default: latest)

$ErrorActionPreference = "Stop"
$Repo = "laoto2/agy-byom"
$BinDir = Join-Path $env:LOCALAPPDATA "agy-byom\bin"
$BinPath = Join-Path $BinDir "agy-byom.exe"
$OldBinPath = Join-Path $BinDir "agy-byom.exe.old"

$Arch = if ([Environment]::Is64BitOperatingSystem) {
    if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") { "arm64" } else { "amd64" }
} else { throw "32-bit Windows is not supported." }

if ($env:AGY_BYOM_VERSION) {
    $BaseUrl = "https://github.com/$Repo/releases/download/$($env:AGY_BYOM_VERSION)"
    $Tag = $env:AGY_BYOM_VERSION
} else {
    $BaseUrl = "https://github.com/$Repo/releases/latest/download"
    $Tag = "latest"
}
$Asset = "agy-byom-windows-$Arch.exe"

Write-Host "==> Installing agy-byom ($Tag, windows/$Arch)..."
New-Item -ItemType Directory -Force -Path $BinDir | Out-Null
$Tmp = Join-Path $env:TEMP "agy-byom-download.exe"

try {
    Invoke-WebRequest -Uri "$BaseUrl/$Asset" -OutFile $Tmp -UseBasicParsing
    try {
        $Sums = (Invoke-WebRequest -Uri "$BaseUrl/SHA256SUMS.txt" -UseBasicParsing).Content
        $Line = ($Sums -split "`n") | Where-Object { $_ -match [regex]::Escape($Asset) } | Select-Object -First 1
        if ($Line) {
            $Expected = ($Line -split "\s+")[0].Trim().ToLower()
            $Actual = (Get-FileHash $Tmp -Algorithm SHA256).Hash.ToLower()
            if ($Actual -ne $Expected) { throw "Checksum mismatch for $Asset - aborting." }
            Write-Host "Checksum verified"
        }
    } catch [System.Net.WebException] { }
    if (Test-Path $OldBinPath) { Remove-Item -Force $OldBinPath -ErrorAction SilentlyContinue }
    if (Test-Path $BinPath) { Move-Item -Force $BinPath $OldBinPath }
    Move-Item -Force $Tmp $BinPath
    Remove-Item -Force $OldBinPath -ErrorAction SilentlyContinue
    Write-Host "Downloaded release binary: $BinPath"
} catch {
    Remove-Item -Force $Tmp -ErrorAction SilentlyContinue
    throw "Could not download $Asset. If no release exists yet, clone the repo and run install.ps1 (requires Go 1.26+). Original error: $_"
}

# Add BinDir to User PATH if missing
$UserPath = [Environment]::GetEnvironmentVariable("Path", "User")
if (($UserPath -split ";") -notcontains $BinDir) {
    $NewPath = if ([string]::IsNullOrWhiteSpace($UserPath)) { $BinDir } else { "$UserPath;$BinDir" }
    [Environment]::SetEnvironmentVariable("Path", $NewPath, "User")
    $env:Path = "$env:Path;$BinDir"
    Write-Host "Added $BinDir to user PATH (restart terminals to pick it up)"
}

Write-Host "==> Installing background service & Antigravity integration..."
& $BinPath install --sync
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "==> Installing BYOM Studio plugin..."
& $BinPath install-plugin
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
Write-Host "  1. Close all Antigravity IDE windows and open via Desktop shortcut 'Antigravity IDE (BYOM)'"
Write-Host "     (or open http://127.0.0.1:24180/ui/ in any browser)"
Write-Host "  2. In BYOM Studio -> Providers & APIs, paste Base URL & API key, fetch models, Save & Apply."
Write-Host "  3. Restart Antigravity IDE via 'Antigravity IDE (BYOM)' once - your models appear in the picker + Executor slot."