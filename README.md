# agy-byom — BYOM / BYOK cho Google Antigravity (Bản Tiếng Việt)

[![CI](https://github.com/laoto2/agy-byom/actions/workflows/ci.yml/badge.svg)](https://github.com/laoto2/agy-byom/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/laoto2/agy-byom?sort=semver)](https://github.com/laoto2/agy-byom/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

**Mang Model & API Key riêng (BYOM / BYOK) vào Google Antigravity — App 2.0, Antigravity IDE và CLI.** Thêm bất kỳ model tương thích OpenAI hoặc Anthropic Messages nào — OpenRouter, DeepSeek, Ollama, vLLM hoặc API riêng của bạn — vào **danh sách chọn Model** và ô **Executor Model**, chạy **song song với các model gốc Gemini, Claude và GPT**. Phiên đăng nhập Google OAuth của bạn được giữ nguyên hoàn toàn.

<p align="center">
  <img src="docs/images/byom-studio.png" alt="BYOM Studio sidecar bên trong Antigravity IDE" width="720" />
</p>

> **BYOM** (Bring Your Own Model) · **BYOK** (Bring Your Own Key) · Chạy cục bộ (Local-first) · Không ảnh hưởng Google OAuth · Hỗ trợ Windows / Linux / macOS

---

## Tại sao dùng agy-byom?

Antigravity có sẵn các model gốc rất mạnh, nhưng có thể bạn đang có sẵn API của OpenRouter, DeepSeek, Ollama cục bộ hoặc endpoint tương thích OpenAI/Anthropic riêng. **agy-byom** là một gateway cục bộ đóng gói gọn trong **1 file chạy duy nhất**, giúp đăng ký các model riêng đó trực tiếp vào danh mục của Antigravity để chọn dùng như model có sẵn — kể cả làm **Executor** trong chế độ Orchestrator — mà không ghi đè hay ảnh hưởng tới gói đăng ký Google hiện tại.

| Tính năng | Cách hoạt động |
|---|---|
| **Model riêng ngay trong danh sách chọn** | Chèn vào các khe dự phòng chưa dùng (`MODEL_PLACEHOLDER_M334..M365`) song song với Gemini / Claude / GPT |
| **Model Executor tùy chỉnh** | Đăng ký vào `orchestrator-model-roles.executors` — chọn model BYOK cho tác vụ tìm kiếm, sửa code, build và test |
| **Giữ nguyên model gốc** | Mọi yêu cầu tới Google/Claude/GPT đi thẳng với header OAuth gốc của bạn |
| **Hỗ trợ đủ App 2.0 + IDE + CLI** | Một lần bấm `Lưu & Áp dụng` đồng bộ cả 3 bề mặt; trên Windows tự tạo sẵn bộ khởi chạy `launch-antigravity-ide.vbs` và shortcut Desktop **`Antigravity IDE (BYOM)`** cho Antigravity IDE 1.107+ (`agy.exe --hub`) |
| **Điều khiển mức suy luận (Thinking)** | Ánh xạ mức Low / Medium / High / Extra sang adaptive thinking của Anthropic hoặc reasoning của OpenAI |
| **Giao diện BYOM Studio tiếng Việt** | Cấu hình nhà cung cấp, quét danh sách model, kiểm tra kết nối, lưu & áp dụng ngay trong panel bên phải IDE |

---

## Cài đặt nhanh

### 1 dòng lệnh (không cần Go, không cần clone — tải sẵn binary)

**Windows (PowerShell):**

```powershell
irm https://raw.githubusercontent.com/laoto2/agy-byom/main/get.ps1 | iex
```

**Linux / macOS:**

```bash
curl -fsSL https://raw.githubusercontent.com/laoto2/agy-byom/main/get.sh | bash
```

Lệnh trên sẽ tự động tải bản [release binary](https://github.com/laoto2/agy-byom/releases/latest) mới nhất (kiểm tra mã SHA256), cài dịch vụ tự chạy nền, tích hợp Antigravity (App 2.0 / IDE / CLI), cài plugin **BYOM Studio** (đã nhúng sẵn trong binary) và trên Windows sẽ tự tạo luôn shortcut **`Antigravity IDE (BYOM)`** trên Desktop.

<details>
<summary>Hoặc build từ mã nguồn (cần Go 1.26+)</summary>

**Windows (PowerShell):**

```powershell
git clone https://github.com/laoto2/agy-byom.git; cd agy-byom
.\install.ps1
```

**Linux / macOS:**

```bash
git clone https://github.com/laoto2/agy-byom.git && cd agy-byom
./install.sh              # hoặc: make setup
```

</details>

### Thêm model chỉ trong 3 bước

1. Trên **Windows**, tắt hẳn toàn bộ cửa sổ Antigravity IDE rồi mở lại bằng shortcut **`Antigravity IDE (BYOM)`** trên Desktop (trên Linux/macOS chỉ cần mở lại Antigravity).
2. Mở **BYOM Studio** ở khung bên phải IDE (hoặc mở `http://127.0.0.1:24180/ui/`).
3. Vào mục **Nhà cung cấp & API** → chọn mẫu (OpenAI-Compatible, Anthropic, OpenRouter, DeepSeek, Ollama/vLLM) → dán **Base URL** + **API key** → bấm **Tải model** → **Kiểm tra** → bấm **Lưu & Áp dụng**.
4. Khởi động lại Antigravity một lần (trên Windows mở bằng **`Antigravity IDE (BYOM)`**) → các model của bạn sẽ hiện ngay trong danh sách chọn **Model** và **Executor Model** bên cạnh model gốc.

> **Hỗ trợ Antigravity IDE trên Windows (`1.107+` dùng `agy.exe --hub`):** `Lưu & Áp dụng` vừa đồng bộ `settings.json` (cho bản LS cũ) vừa sinh sẵn `%APPDATA%\agy-byom\launch-antigravity-ide.vbs` và shortcut Desktop **`Antigravity IDE (BYOM)`**. Khi mở bằng shortcut này, trình khởi chạy tự đảm bảo gateway `agy-byom.exe` đang chạy nền độc lập rồi truyền `CLOUD_CODE_URL` / `GOOGLE_GEMINI_BASE_URL` / `GEMINI_API_KEY` riêng cho `Antigravity IDE.exe` mà không làm bẩn biến môi trường toàn hệ thống.

<details>
<summary>Cài thủ công &amp; nhập cấu hình từ OMP (tùy chọn)</summary>

```powershell
# Windows
$env:GOOS="windows"; $env:GOARCH="amd64"
go build -trimpath -ldflags="-s -w" -o agy-byom.exe .\cmd\agy-byom
.\agy-byom.exe install
.\agy-byom.exe install-plugin
.\agy-byom.exe doctor
```

```bash
# Linux / macOS
make install-local
agy-byom install
agy-byom install-plugin
agy-byom doctor
```

Nhập cấu hình từ OMP nếu có (`~/.omp/agent/models.yml`): `agy-byom sync-omp`.

</details>

Xem thêm [docs/CROSS_PLATFORM.md](docs/CROSS_PLATFORM.md) và [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) để biết chi tiết.

---

## Tính năng chính

- **Chuyển đổi giao thức:** Gemini wire ↔ Anthropic Messages / OpenAI-compatible, hỗ trợ streaming SSE, gọi công cụ (tool calling), đa phương tiện (ảnh/video), ngân sách thinking thích ứng và kiểm soát prompt cache.
- **Định tuyến thông minh:** ánh xạ tầng (flash/pro), chặn tác vụ nền (background guard), tự chuyển đa phương tiện, ngắt mạch (circuit breaker), giới hạn tốc độ và tự động dự phòng khi gặp lỗi 429/5xx.
- **Plugin BYOM Studio:** giao diện điều khiển tiếng Việt tích hợp ngay trong sidecar IDE + công cụ MCP chỉ đọc (`byom_status`, `byom_stats`, `byom_routes`). Không đăng ký lifecycle hook (an toàn tuyệt đối cho cả App 2.0 và IDE).
- **Web UI nhúng sẵn:** bảng điều khiển đầy đủ tại `http://127.0.0.1:24180/ui/`.
- **Bảo mật ưu tiên cục bộ (Local-first):** chỉ lắng nghe loopback `127.0.0.1`, chống DNS-rebinding, chặn SSRF trên URL và chuyển hướng upstream, kho cấu hình quyền `0600`, che khóa bí mật trên mọi phản hồi API và giám sát không lưu nội dung prompt.

---

## Bảng lệnh CLI

| Lệnh | Mô tả |
|---|---|
| `agy-byom serve` | Khởi chạy gateway cục bộ + giao diện Web UI |
| `agy-byom agy [--model ...]` | Mở phiên `agy` CLI cô lập đi qua gateway (giữ nguyên OAuth) |
| `agy-byom install` | Cài dịch vụ chạy nền hệ điều hành + tích hợp Antigravity |
| `agy-byom install-plugin` | Cài plugin BYOM Studio (nhúng sẵn trong binary; thêm `--source` nếu dùng bản từ repo) |
| `agy-byom sync-antigravity [--remove]` | Đồng bộ hoặc gỡ cấu hình BYOM khỏi Antigravity |
| `agy-byom sync-omp` | Tùy chọn: nhập cấu hình từ OMP `models.yml` |
| `agy-byom status` / `doctor` | Xem trạng thái trực tiếp / chẩn đoán & thử kết nối upstream |
| `agy-byom uninstall [--purge]` | Gỡ dịch vụ, hook/launcher và tùy chọn xóa sạch kho cấu hình + plugin |
| `agy-byom mcp` | Chạy máy chủ MCP stdio giám sát |

---

## Kiến trúc tổng quan

```mermaid
flowchart LR
    A["Antigravity App 2.0 / IDE / CLI"] -->|"Gemini wire"| B["agy-byom (127.0.0.1:24180)"]
    A -->|"Danh mục CloudCode"| C["Chèn khe model dự phòng"]
    B --> D["Bảo vệ + Định tuyến thông minh"]
    D --> E["Bộ chuyển đổi giao thức"]
    E -->|"HTTPS + Chặn SSRF"| F["Nhà cung cấp BYOK của bạn"]
    C -.->|"Đi thẳng OAuth"| G["Google / Claude / GPT gốc"]
    B --> H["BYOM Studio sidecar + Web UI"]
```

Các yêu cầu gửi tới model gốc không đi qua bộ chuyển đổi mà truyền thẳng với phiên OAuth hiện có. Model BYOM chỉ sử dụng các khe enum dự phòng và vai trò executor bổ sung.

---

## Build đa nền tảng

```bash
make cross
# dist/agy-byom-{linux-amd64,linux-arm64,darwin-amd64,darwin-arm64,windows-amd64.exe}
```

## Giấy phép

[MIT](LICENSE)
