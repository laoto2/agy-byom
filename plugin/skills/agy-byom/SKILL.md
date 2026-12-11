---
name: agy-byom
description: Giám sát và chẩn đoán gateway cục bộ agy-byom cho các model tùy chỉnh / BYOK trên Antigravity.
---

# Kỹ năng giám sát & chẩn đoán agy-byom

Dùng kỹ năng này khi người dùng cần kiểm tra sức khỏe gateway, tỷ lệ trúng cache, độ trễ, hành vi định tuyến hoặc xử lý sự cố với `agy-byom`.

## Công cụ giám sát chỉ đọc (Ưu tiên)
Khi máy chủ MCP `agy-byom-telemetry` được bật, hãy dùng các công cụ chỉ đọc trước:
- `byom_status` — thời gian chạy gateway, địa chỉ endpoint, trạng thái nhà cung cấp & bộ ngắt mạch, trạng thái đồng bộ Antigravity
- `byom_stats` — tổng yêu cầu, tỷ lệ cache hit, TTFT/độ trễ, thống kê theo từng model, lịch sử siêu dữ liệu yêu cầu gần đây
- `byom_routes` — ánh xạ tầng đang dùng (`flash`, `flash_lite`, `pro`), bảo vệ tác vụ nền, tự định tuyến đa phương tiện, thứ tự dự phòng

Bạn cũng có thể mở bảng điều khiển sidecar **BYOM Studio** hoặc giao diện Web UI đầy đủ tại `http://127.0.0.1:24180/ui/`.

## Lệnh CLI chẩn đoán (Khi cần chạy shell)
- Xem trạng thái trực tiếp: `agy-byom status`
- Chẩn đoán toàn bộ & kiểm tra kết nối upstream: `agy-byom doctor`
- Nhập lại model từ OMP (`~/.omp/agent/models.yml`): `agy-byom sync-omp`
- Đồng bộ vào cấu hình Antigravity: `agy-byom sync-antigravity`
