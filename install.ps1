$ErrorActionPreference = "Stop"

# Trình cài đặt từ mã nguồn cho agy-byom trên Windows (PowerShell).
$RepoDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$BinDir = Join-Path $env:LOCALAPPDATA "agy-byom\bin"
$BinPath = Join-Path $BinDir "agy-byom.exe"
$NewBinPath = Join-Path $BinDir "agy-byom.new.exe"
$OldBinPath = Join-Path $BinDir "agy-byom.exe.old"

if (-not (Get-Command go -ErrorAction SilentlyContinue)) {
    Write-Error "Cần Go 1.26+ để build agy-byom từ mã nguồn."
    exit 1
}

$TargetArch = if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") { "arm64" } else { "amd64" }
Write-Host "==> Đang build agy-byom.exe (windows/$TargetArch)..."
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

Get-ChildItem $BinDir -Filter "agy-byom.exe.old*" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
if (Test-Path $BinPath) { Move-Item -Force $BinPath "$BinPath.old.$(Get-Date -Format 'yyyyMMddHHmmss')" }
Move-Item -Force $NewBinPath $BinPath
Get-ChildItem $BinDir -Filter "agy-byom.exe.old*" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
Write-Host "Đã cài đặt binary: $BinPath"

# Thêm BinDir vào User PATH nếu chưa có
$UserPath = [Environment]::GetEnvironmentVariable("Path", "User")
if (-not ($UserPath -split ";" | Where-Object { $_ -eq $BinDir })) {
    $NewPath = if ([string]::IsNullOrWhiteSpace($UserPath)) { $BinDir } else { "$UserPath;$BinDir" }
    [Environment]::SetEnvironmentVariable("Path", $NewPath, "User")
    $env:Path = "$env:Path;$BinDir"
    Write-Host "Đã thêm $BinDir vào User PATH."
}

Write-Host "==> Đang cài tự khởi động Windows & tích hợp Antigravity..."
& $BinPath install --sync
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "==> Đang cài plugin Antigravity (BYOM Studio, MCP, Rules, Skill)..."
& $BinPath install-plugin --source (Join-Path $RepoDir "plugin")
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

# Tạo shortcut Desktop 'Antigravity IDE (BYOM)' nếu máy đã cài Antigravity IDE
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
        $sc.Description = "Mở Antigravity IDE kèm gateway cục bộ agy-byom"
        $sc.Save()
        Write-Host "Đã tạo shortcut trên Desktop: $lnkPath"
    } catch {
        Write-Host "Lưu ý: không thể tự tạo shortcut trên Desktop: $_"
    }
}

Write-Host "==> Đang chạy chẩn đoán..."
& $BinPath doctor

Write-Host ""
Write-Host "Hoàn tất!"
Write-Host "  1. Tắt hẳn mọi cửa sổ Antigravity IDE rồi mở lại qua shortcut 'Antigravity IDE (BYOM)' trên Desktop"
Write-Host "     (hoặc mở http://127.0.0.1:24180/ui/ bằng trình duyệt)"
Write-Host "  2. Trong BYOM Studio -> Nhà cung cấp & API, dán Base URL & API key, tải model rồi bấm Lưu & Áp dụng."
