# Kiến trúc & Thiết kế Bảo mật

## 1. Đường ống xử lý yêu cầu (Request Pipeline)

### A. Proxy chuẩn Gemini (`/v1beta/*`, `/v1/*`, `/models/*`)

1. **Tiếp nhận (`internal/server/proxy.go`):** đọc phần thân yêu cầu có giới hạn kích thước (tối đa 32 MB cho dữ liệu đa phương tiện). Lệnh `:countTokens` được ước lượng cục bộ không cần gọi upstream.
2. **Giới hạn an toàn (`internal/router/breaker.go`):** áp dụng giới hạn tốc độ trượt 60 giây (`MaxRequestsPerMinute`) và số yêu cầu đồng thời tối đa (`MaxConcurrent`).
3. **Định tuyến thông minh (`internal/router/router.go`):**
   - **Bảo vệ tác vụ nền (Background Guard):** nhận diện các lệnh phụ (tạo tiêu đề, tóm tắt `/compact`) để chuyển sang `BackgroundModel` ở mức `minimal`.
   - **Tra cứu trực tiếp:** phân giải `provider/model`, `alias` hoặc `id` (hỗ trợ hậu tố `@effort`).
   - **Định tuyến theo tầng:** ánh xạ các bí danh tầng (`flash`, `flash_lite`, `pro`, `byom-fast`, `byom-pro`).
   - **Tự chuyển đa phương tiện:** tự động chuyển sang `MultimodalModel` khi yêu cầu có hình ảnh hoặc video mà model đích chỉ hỗ trợ văn bản.
   - **Dự phòng & ngắt mạch:** sắp xếp các đích dự phòng ưu tiên các mạch đang khỏe hoặc khe dò half-open.
4. **Chuyển đổi giao thức (`internal/protocol/`):**
   - **Anthropic Messages (`translate_req.go`, `translate_resp.go`, `sanitize.go`):** chuẩn hóa JSON Schema, gộp lượt cùng vai trò, sắp xếp khối `thinking` trước `tool_use`, sửa các cặp tool bị khuyết do nén ngữ cảnh và chèn tối đa 4 điểm cache `ephemeral`.
   - **Chuẩn OpenAI (`openai.go`):** chuyển đổi `/v1/chat/completions` cả unary lẫn streaming SSE, truyền `reasoning_effort`, kiểm tra cặp tool-call/result và phát sự kiện tool call đúng thứ tự index.

### B. Tích hợp CloudCode & AICode (`internal/server/cloudcode.go`)

- Chỉ bổ sung dữ liệu ở 3 endpoint siêu dữ liệu để Antigravity hiển thị model BYOM bên cạnh model gốc:
  - `POST /v1internal:fetchAvailableModels` → `InjectBYOMModelsIntoCatalog`
  - `POST /v1internal:listExperiments` → `InjectOrchestratorRolesIntoExperiments`
  - `GET /v1alpha:fetchConfig` → `InjectOrchestratorRolesIntoAICodeConfig`
- Mọi lưu lượng CloudCode/AICode khác — bao gồm toàn bộ prompt gửi tới model Google/Claude/GPT gốc — đều được truyền thẳng nguyên vẹn với header OAuth của bạn.

### B2. Ba bề mặt tích hợp (`internal/antigravity/`)

| Bề mặt | Cơ chế | Tệp liên quan |
|---|---|---|
| **Antigravity IDE (Windows 1.107+ / `agy --hub`)** | Trình khởi chạy `launch-antigravity-ide.vbs` + `.cmd` (và shortcut Desktop `Antigravity IDE (BYOM)`) tự bật gateway độc lập và nạp `CLOUD_CODE_URL` / `GOOGLE_GEMINI_BASE_URL` / `AICODE_ENDPOINT_URL` / `GEMINI_API_KEY` riêng cho tiến trình IDE | `%APPDATA%\agy-byom\launch-antigravity-ide.{cmd,vbs}` (`envhook.go`) |
| **Desktop App 2.0 (Linux / macOS)** | Shell hook an toàn chỉ chèn biến môi trường khi `ANTIGRAVITY_RESOLVING_ENVIRONMENT=1` và `/healthz` phản hồi; tự xóa sạch biến ở terminal con | `env.sh` + khối đánh dấu trong shell RC (`envhook.go`) |
| **Antigravity CLI (`agy`) & IDE LS cũ** | Ghi `customModelsConfig.customModels` vào cấu hình CLI và `jetski.cloudCodeUrl` + `codeiumDev.languageServerEnv` vào `settings.json` của IDE kèm sao lưu `.agy-byom.bak` | `settings.go`, `idesettings.go` |

---

## 2. Plugin Antigravity & BYOM Studio (`plugin/`)

- **Sidecar BYOM Studio (`plugin/sidecars/byom_studio/`):** giao diện tiếng Việt 5 tab nằm gọn trong khung phụ IDE (`Tổng quan`, `Nhà cung cấp & API`, `Định tuyến & An toàn`, `Luồng yêu cầu`, `Đồng bộ Antigravity`).
- **Máy chủ MCP (`plugin/mcp_config.json`):** cung cấp 3 công cụ chỉ đọc `byom_status`, `byom_stats` và `byom_routes`.
- **Không dùng lifecycle hook:** tránh lỗi crash của LS 2.5.x với `SessionStart`; mọi thông tin trạng thái được hiển thị qua BYOM Studio và MCP.

---

## 3. Mô hình bảo mật

| Lớp | Kiểm soát | Triển khai |
|---|---|---|
| Gắn mạng | Chỉ lắng nghe loopback (`127.0.0.1`, `localhost`, `::1`); từ chối `0.0.0.0` cả khi Đọc & Lưu | `internal/config/validate.go`, `store.go` |
| Admin API (`/api/v1/*`) | Kiểm tra `Host` loopback, chặn `Sec-Fetch-Site: cross-site`, lọc `Origin`, bắt buộc JSON & `POST` khi ghi | `internal/server/api.go`, `server.go` |
| Chống SSRF đầu ra | Máy chủ từ xa bắt buộc `https://`; chặn metadata đám mây & IP link-local; `CheckRedirect` kiểm tra lại từng bước và gỡ bí mật khi đổi host | `internal/config/validate.go`, `server.go` |
| Bảo vệ khóa bí mật | `SecretString` che API key; che `CustomHeaders`; ghi nguyên tử quyền `0600` và từ chối symlink | `internal/config/secret.go`, `types.go`, `store.go` |
| Riêng tư giám sát | Không lưu nội dung prompt; lọc sạch phần phản hồi lỗi upstream trước khi lưu `metrics.json` | `internal/server/proxy.go`, `internal/telemetry/store.go` |
