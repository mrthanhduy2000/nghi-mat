#!/bin/bash
# Nhấp đúp trong Finder để cập nhật bản Mac, giữ lịch và dữ liệu.
set -euo pipefail
cd "$(dirname "$0")"
echo "Đang kiểm tra và cập nhật Nghỉ Mắt 1.3 (mã 6.3.0)…"
bash ./NghiMat-Mac-LuuChayNgay.sh install --cleanup --if-needed
echo
echo "Đã xong. Nhấn biểu tượng mắt trên thanh menu để mở Nghỉ Mắt."
