# Hướng dẫn đa nền tảng (Windows / Linux / macOS)

## Đường dẫn mặc định theo hệ điều hành

| Thành phần | Linux | macOS | Windows |
|---|---|---|---|
| Kho cấu hình (Vault) | `~/.config/agy-byom/config.json` | `~/Library/Application Support/agy-byom/config.json` | `%AppData%\agy-byom\config.json` |
| Kho số liệu giám sát | `~/.config/agy-byom/data/metrics.json` | `~/Library/Application Support/agy-byom/data/metrics.json` | `%AppData%\agy-byom\data\metrics.json` |
| Cấu hình OMP | `~/.omp/agent/models.yml` | `~/.omp/agent/models.yml` | `%USERPROFILE%\.omp\agent\models.yml` |
| Cài đặt Antigravity CLI | `~/.gemini/antigravity-cli/settings.json` | `~/.gemini/antigravity-cli/settings.json` | `%USERPROFILE%\.gemini\antigravity-cli\settings.json` |
| Plugin Antigravity | `~/.gemini/config/plugins/agy-byom` | `~/.gemini/config/plugins/agy-byom` | `%USERPROFILE%\.gemini\config\plugins\agy-byom` |
| Dịch vụ chạy nền | `~/.config/systemd/user/agy-byom.service` | `~/Library/LaunchAgents/io.agy.byom.plist` | `%AppData%\Microsoft\Windows\Start Menu\Programs\Startup\agy-byom.vbs` |
| Trình khởi chạy / Hook | `~/.config/agy-byom/env.sh` + Shell RC | `~/Library/Application Support/agy-byom/env.sh` + Shell RC | `%AppData%\agy-byom\launch-antigravity-ide.vbs` (+ `.cmd`) |

> Đặt biến môi trường `AGY_BYOM_CONFIG_DIR` nếu muốn đổi thư mục lưu cấu hình và số liệu trên bất kỳ hệ điều hành nào.

---

## Windows

1. **Cài nhanh 1 lệnh (khuyên dùng):**
   ```powershell
   irm https://raw.githubusercontent.com/laoto2/agy-byom/main/get.ps1 | iex
   ```
   Hoặc cài từ mã nguồn (cần Go 1.26+):
   ```powershell
   git clone https://github.com/laoto2/agy-byom.git; cd agy-byom
   .\install.ps1
   ```
2. **Cách hoạt động của dịch vụ & trình khởi chạy:**
   - `agy-byom install` tạo `%APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\agy-byom.vbs` (chạy ẩn không hiện cửa sổ CMD) và khởi chạy gateway ngay lập tức.
   - `sync-antigravity` sinh ra:
     - `%APPDATA%\agy-byom\launch-antigravity-ide.cmd` + `launch-antigravity-ide.vbs` (dành cho **Antigravity IDE** `1.107+` dùng `agy.exe --hub`): tự kiểm tra và bật `agy-byom.exe serve` độc lập nếu đang tắt, nạp `CLOUD_CODE_URL` / `GOOGLE_GEMINI_BASE_URL` / `AICODE_ENDPOINT_URL` / `GEMINI_API_KEY` rồi mở `Antigravity IDE.exe` hoàn toàn không nháy cửa sổ CMD.
     - `%APPDATA%\agy-byom\launch-antigravity.cmd` (dành cho **Antigravity Desktop App 2.0**, có tự fallback sang `Antigravity IDE.exe`).
   - Cả `get.ps1` và `install.ps1` đều tự động tạo shortcut **`Antigravity IDE (BYOM)`** trên Desktop dùng icon chuẩn của Antigravity IDE, giúp mở 1 click mà không ảnh hưởng biến môi trường toàn Windows.

---

## Linux

1. **Cài binary:**
   ```bash
   make install-local
   ```
   Đảm bảo `~/.local/bin` nằm trong `PATH`.
2. **Cài dịch vụ & plugin:**
   ```bash
   agy-byom install
   agy-byom install-plugin
   agy-byom doctor
   ```
3. **Xem trạng thái dịch vụ & nhật ký:**
   ```bash
   systemctl --user status agy-byom.service
   journalctl --user -u agy-byom.service -n 50 --no-pager
   ```

---

## macOS (Apple Silicon & Intel)

1. **Build & cài binary:**
   ```bash
   go build -trimpath -ldflags="-s -w" -o agy-byom ./cmd/agy-byom
   mkdir -p ~/.local/bin
   install -m 755 agy-byom ~/.local/bin/agy-byom
   ```
2. **Cài LaunchAgent & plugin:**
   ```bash
   agy-byom install
   agy-byom install-plugin
   agy-byom doctor
   ```
   - `agy-byom install` ghi `~/Library/LaunchAgents/io.agy.byom.plist` và nạp qua `launchctl`.
   - Log của gateway nằm tại `~/Library/Logs/agy-byom.log`.

---

## Gỡ cài đặt sạch sẽ

```bash
# Gỡ dịch vụ chạy nền, hook/launcher và các mục BYOM trong settings.json:
agy-byom uninstall

# Xóa luôn kho cấu hình, số liệu giám sát và plugin đã cài:
agy-byom uninstall --purge
```
