# Trình cài đặt 1 lệnh cho agy-byom trên Windows (PowerShell).
#
#   irm https://raw.githubusercontent.com/laoto2/agy-byom/main/get.ps1 | iex
#
# Tự động tải binary release mới nhất (không cần Go), cài dịch vụ chạy nền,
# tích hợp Antigravity (App 2.0 / IDE / CLI), cài plugin BYOM Studio
# và tạo shortcut Desktop 'Antigravity IDE (BYOM)'.
#
# Biến môi trường tùy chọn: $env:AGY_BYOM_VERSION (chọn phiên bản cụ thể, mặc định: latest)

$ErrorActionPreference = "Stop"
$Repo = "laoto2/agy-byom"
$BinDir = Join-Path $env:LOCALAPPDATA "agy-byom\bin"
$BinPath = Join-Path $BinDir "agy-byom.exe"
$OldBinPath = Join-Path $BinDir "agy-byom.exe.old"

$Arch = if ([Environment]::Is64BitOperatingSystem) {
    if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") { "arm64" } else { "amd64" }
} else { throw "Không hỗ trợ Windows 32-bit." }

if ($env:AGY_BYOM_VERSION) {
    $BaseUrl = "https://github.com/$Repo/releases/download/$($env:AGY_BYOM_VERSION)"
    $Tag = $env:AGY_BYOM_VERSION
} else {
    $BaseUrl = "https://github.com/$Repo/releases/latest/download"
    $Tag = "latest"
}
$Asset = "agy-byom-windows-$Arch.exe"

Write-Host "==> Đang cài đặt agy-byom ($Tag, windows/$Arch)..."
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
            if ($Actual -ne $Expected) { throw "Sai mã kiểm tra SHA256 cho $Asset — dừng cài đặt." }
            Write-Host "Đã xác minh mã SHA256 hợp lệ"
        }
    } catch [System.Net.WebException] { }
    Get-ChildItem $BinDir -Filter "agy-byom.exe.old*" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    if (Test-Path $BinPath) { Move-Item -Force $BinPath "$BinPath.old.$(Get-Date -Format 'yyyyMMddHHmmss')" }
    Move-Item -Force $Tmp $BinPath
    Get-ChildItem $BinDir -Filter "agy-byom.exe.old*" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    Write-Host "Đã tải binary release: $BinPath"
} catch {
    Remove-Item -Force $Tmp -ErrorAction SilentlyContinue
    throw "Không thể tải $Asset. Nếu chưa có bản release, hãy clone repo và chạy install.ps1 (cần Go 1.26+). Lỗi gốc: $_"
}

# Thêm BinDir vào User PATH nếu chưa có
$UserPath = [Environment]::GetEnvironmentVariable("Path", "User")
if (($UserPath -split ";") -notcontains $BinDir) {
    $NewPath = if ([string]::IsNullOrWhiteSpace($UserPath)) { $BinDir } else { "$UserPath;$BinDir" }
    [Environment]::SetEnvironmentVariable("Path", $NewPath, "User")
    $env:Path = "$env:Path;$BinDir"
    Write-Host "Đã thêm $BinDir vào User PATH (mở terminal mới để nhận lệnh agy-byom)"
}

Write-Host "==> Đang cài dịch vụ chạy nền & tích hợp Antigravity..."
& $BinPath install --sync
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "==> Đang cài plugin BYOM Studio..."
& $BinPath install-plugin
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
Write-Host "  3. Mở lại Antigravity IDE qua 'Antigravity IDE (BYOM)' một lần — các model sẽ hiện ngay trong danh sách chọn Model."
