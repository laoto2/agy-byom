#!/usr/bin/env bash
set -euo pipefail

# Trình cài đặt từ mã nguồn cho agy-byom trên Linux và macOS.
# Build binary, cài dịch vụ chạy nền + hook Antigravity Desktop,
# cài plugin BYOM Studio và kiểm tra sức khỏe gateway.

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="${HOME}/.local/bin"
BIN_PATH="${BIN_DIR}/agy-byom"

if ! command -v go >/dev/null 2>&1; then
  echo "Lỗi: Cần Go 1.26+ để build agy-byom từ mã nguồn." >&2
  exit 1
fi

echo "==> Đang build agy-byom..."
mkdir -p "${BIN_DIR}"
(cd "${REPO_DIR}" && go build -trimpath -ldflags="-s -w" -o "${BIN_PATH}" ./cmd/agy-byom)
chmod 755 "${BIN_PATH}"
echo "✓ Đã cài đặt binary: ${BIN_PATH}"

echo "==> Đang cài dịch vụ chạy nền & tích hợp Antigravity..."
"${BIN_PATH}" install --sync

echo "==> Đang cài plugin Antigravity (BYOM Studio, MCP, Rules, Skill)..."
"${BIN_PATH}" install-plugin --source "${REPO_DIR}/plugin"

echo "==> Đang chạy chẩn đoán..."
"${BIN_PATH}" doctor || true

echo ""
echo "Hoàn tất!"
echo "  1. Mở Antigravity IDE -> khung bên phải -> BYOM Studio"
echo "     (hoặc mở http://127.0.0.1:24180/ui/ bằng trình duyệt)"
echo "  2. Thêm nhà cung cấp, dán Base URL & API key, chọn hoặc tải model rồi bấm Lưu & Áp dụng."
if [[ ":${PATH}:" != *":${BIN_DIR}:"* ]]; then
  echo ""
  echo "Lưu ý: Thêm ${BIN_DIR} vào PATH nếu muốn chạy lệnh \`agy-byom\` trong terminal:"
  echo "  export PATH=\"\$HOME/.local/bin:\$PATH\""
fi
