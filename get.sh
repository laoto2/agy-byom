#!/usr/bin/env bash
set -euo pipefail

# Trình cài đặt 1 lệnh cho agy-byom (Linux / macOS).
#
#   curl -fsSL https://raw.githubusercontent.com/laoto2/agy-byom/main/get.sh | bash
#
# Tải binary release mới nhất (không cần Go), cài dịch vụ chạy nền + tích hợp
# Antigravity (App 2.0, IDE, CLI) và plugin BYOM Studio nhúng sẵn trong binary.
#
# Biến môi trường tùy chọn:
#   AGY_BYOM_VERSION   chọn tag phát hành (mặc định: latest)
#   AGY_BYOM_BIN_DIR   thư mục cài đặt (mặc định: ~/.local/bin)

REPO="laoto2/agy-byom"
BIN_DIR="${AGY_BYOM_BIN_DIR:-${HOME}/.local/bin}"
BIN_PATH="${BIN_DIR}/agy-byom"

say() { printf '%s\n' "$*"; }
die() { printf 'Lỗi: %s\n' "$*" >&2; exit 1; }

command -v curl >/dev/null 2>&1 || die "Cần có công cụ curl."

OS="$(uname -s)"
ARCH="$(uname -m)"
case "${OS}" in
  Linux)  OS=linux ;;
  Darwin) OS=darwin ;;
  *) die "Hệ điều hành chưa hỗ trợ: ${OS}. Trên Windows hãy dùng get.ps1 hoặc install.ps1." ;;
esac
case "${ARCH}" in
  x86_64|amd64) ARCH=amd64 ;;
  aarch64|arm64) ARCH=arm64 ;;
  *) die "Kiến trúc chưa hỗ trợ: ${ARCH}" ;;
esac

if [[ -n "${AGY_BYOM_VERSION:-}" ]]; then
  TAG="${AGY_BYOM_VERSION}"
  BASE_URL="https://github.com/${REPO}/releases/download/${TAG}"
else
  TAG="latest"
  BASE_URL="https://github.com/${REPO}/releases/latest/download"
fi
ASSET="agy-byom-${OS}-${ARCH}"

say "==> Đang cài đặt agy-byom (${TAG}, ${OS}/${ARCH})..."
mkdir -p "${BIN_DIR}"
TMP_FILE="$(mktemp)"
trap 'rm -f "${TMP_FILE}"' EXIT

if curl -fsSL --retry 2 -o "${TMP_FILE}" "${BASE_URL}/${ASSET}"; then
  if SUMS="$(curl -fsSL "${BASE_URL}/SHA256SUMS.txt" 2>/dev/null)"; then
    EXPECTED="$(printf '%s\n' "${SUMS}" | awk -v a="${ASSET}" '$2 == a || $2 == "*"a {print $1; exit}')"
    if [[ -n "${EXPECTED}" ]]; then
      ACTUAL="$(sha256sum "${TMP_FILE}" 2>/dev/null | awk '{print $1}')"
      [[ -z "${ACTUAL}" ]] && ACTUAL="$(shasum -a 256 "${TMP_FILE}" | awk '{print $1}')"
      [[ "${ACTUAL}" == "${EXPECTED}" ]] || die "Sai mã kiểm tra SHA256 cho ${ASSET} — dừng cài đặt."
      say "✓ Đã xác minh mã SHA256 hợp lệ"
    fi
  fi
  install -m 755 "${TMP_FILE}" "${BIN_PATH}"
  say "✓ Đã tải binary release: ${BIN_PATH}"
else
  say "Không thấy binary dựng sẵn cho ${OS}/${ARCH} — chuyển sang build từ mã nguồn..."
  command -v go >/dev/null 2>&1 || die "Không có binary release và chưa cài Go. Hãy cài Go 1.26+ từ https://go.dev/dl/ rồi chạy lại."
  command -v git >/dev/null 2>&1 || die "Cần git để tải mã nguồn."
  SRC_DIR="$(mktemp -d)"
  trap 'rm -rf "${SRC_DIR}" "${TMP_FILE}"' EXIT
  git clone --depth 1 "https://github.com/${REPO}.git" "${SRC_DIR}"
  (cd "${SRC_DIR}" && go build -trimpath -ldflags="-s -w" -o "${BIN_PATH}" ./cmd/agy-byom)
  chmod 755 "${BIN_PATH}"
  say "✓ Đã build từ mã nguồn: ${BIN_PATH}"
fi

say "==> Đang cài dịch vụ chạy nền & tích hợp Antigravity (App 2.0 / IDE / CLI)..."
"${BIN_PATH}" install --sync

say "==> Đang cài plugin BYOM Studio..."
"${BIN_PATH}" install-plugin

say "==> Đang chạy chẩn đoán..."
"${BIN_PATH}" doctor || true

say ""
say "Hoàn tất!"
say "  1. Mở Antigravity (App 2.0 hoặc IDE) -> panel BYOM Studio"
say "     (hoặc mở http://127.0.0.1:24180/ui/ bằng trình duyệt)"
say "  2. Thêm nhà cung cấp, dán Base URL & API key, tải model rồi bấm Lưu & Áp dụng."
say "  3. Khởi động lại Antigravity một lần — các model của bạn sẽ xuất hiện trong danh sách chọn Model & Executor."
if [[ ":${PATH}:" != *":${BIN_DIR}:"* ]]; then
  say ""
  say "Lưu ý: thêm ${BIN_DIR} vào PATH để chạy lệnh \`agy-byom\` trong terminal:"
  say "  export PATH=\"${BIN_DIR}:\$PATH\""
fi
