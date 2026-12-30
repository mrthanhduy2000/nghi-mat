# Nghỉ Mắt 1.2 · Thử nghiệm bộ nhớ với dữ liệu mẫu

## So sánh cùng điều kiện

Mỗi bản khởi động trong một tiến trình mới, chạy 5 lần theo thứ tự luân phiên, cùng cấu hình biên dịch và 3.240 đoạn làm việc giả lập trong 180 ngày. Bảng ghi trung vị bộ nhớ vật lý theo MiB. Mức thay đổi tính trên số byte trước khi làm tròn. Dấu âm cho biết mức giảm.

| Trạng thái | 1.1 | 1.2 | Thay đổi |
|---|---:|---:|---:|
| Swift | 1,69 | 1,69 | ≈ 0% |
| NSApplication | 4,38 | 4,33 | −1,1% |
| Chạy nền, chưa mở bảng | 10,88 | 9,77 | −10,2% |
| Nghỉ giữa phiên | 14,81 | 11,81 | −20,3% |
| Sau nghỉ giữa phiên | 14,84 | 12,06 | −18,7% |
| Bảng nhanh | 24,03 | 24,00 | −0,1% |
| Đóng bảng nhanh | 23,64 | 23,63 | −0,1% |
| Nghỉ ngắn | 31,72 | 31,81 | +0,3% |
| Đóng nhắc nghỉ | 21,95 | 22,03 | +0,4% |
| Bảng nhanh lần 10 | 26,17 | 26,47 | +1,1% |
| Nghỉ ngắn lần 10 | 32,97 | 33,27 | +0,9% |
| Đóng nhắc nghỉ lần 10 | 23,17 | 23,47 | +1,3% |
| Âm báo trong Cài đặt | 35,78 | 35,52 | −0,7% |
| Lịch sử trong Cài đặt | 39,38 | 39,24 | −0,4% |
| Đóng Cài đặt, chờ 1 giây | 38,52 | 38,38 | −0,4% |
| Đỉnh toàn bài đo, kể cả bitmap | 43,92 | 44,20 | +0,6% |

Trong bài thử này, riêng bước tạo NSApplication đã dùng khoảng 4,33 MiB. Một thử nghiệm riêng với AppKit trống sau khi vào vòng lặp chờ ghi nhận 4,53 MiB. Đây là số đo trong môi trường thử, không phải giới hạn bắt buộc của macOS.

Bài thử dùng AppKit không có WindowServer và không phát tiếng. Lời nhắc, bảng nhanh, cửa sổ nghỉ và cài đặt được vẽ ở kích thước tương ứng 366 × 112, 398 × 496, 1.147 × 756 và 940 × 656 pixel. Nút trên thanh menu được thay bằng NSButton trong cửa sổ ẩn. Phần mềm giải phóng bitmap trước khi ghi số đo từng bước. Đỉnh của toàn bài vẫn tính cả bitmap. Những điều kiện này không phản ánh đầy đủ chi phí khi hiển thị thật trên màn hình Retina. Không nên cộng mức giảm của các thành phần riêng rẽ.

## Mở và đóng 100 lần

Ba cặp đo độc lập. Mỗi lượt mở bảng nhanh, đóng lại, hiện nghỉ ngắn rồi đóng. Công cụ kiểm tra rằng cả hai cửa sổ đều đã tháo nội dung sau từng lần đóng. Bảng ghi MiB sau khi đóng lần nghỉ tương ứng.

| Trạng thái | 1.1 | 1.2 | Thay đổi |
|---|---:|---:|---:|
| Lần 1 | 21,86 | 21,95 | +0,4% |
| Lần 10 | 23,83 | 23,36 | −2,0% |
| Lần 25 | 23,08 | 24,41 | +5,8% |
| Lần 50 | 24,24 | 23,77 | −1,9% |
| Lần 75 | 23,64 | 24,28 | +2,7% |
| Lần 100 | 23,84 | 24,63 | +3,3% |

Sau 100 lần đóng, trung vị tăng 0,79 MiB so với 1.1. Ba kết quả của 1.2 nằm trong khoảng 22,97–25,30 MiB, còn bản 1.1 nằm trong khoảng 23,61–25,74 MiB. Mức cao nhất ghi được sau bất kỳ lần đóng nào là 25,36 MiB với 1.2 và 25,74 MiB với 1.1. Các khoảng đo chồng lấn. Chưa có bằng chứng bản 1.2 dùng ít RAM hơn trong tình huống này. Bài thử không đủ để loại trừ rò rỉ chậm khi dùng liên tục nhiều ngày.

## Lịch sử nhiều năm

Trong thí nghiệm tách riêng phần lưu trữ, chạy 5 cặp với 100.000 đoạn trên cùng nền mã 1.1 và chỉ thay HistoryStore.swift. Đỉnh RAM đến khi đọc xong hai kho giảm từ 24,25 xuống 14,53 MiB, tương đương 40,1%. Sau khi chạy nền, mức dùng giảm từ 22,88 xuống 19,38 MiB. Sau mỗi lần chạy, bộ thử đối chiếu số đoạn trong ứng dụng và hai kho cùng tổng thời lượng. Kết quả này dành cho bộ dữ liệu lớn giả lập.

Trên lõi C# của Windows, bộ nhớ .NET còn giữ sau khi nạp 100.000 đoạn giảm từ 19,30 xuống 3,02 MiB. Đây là phần chênh lệch sau thu gom bộ nhớ trong CheckCore trên Mac. Chưa đo toàn bộ ứng dụng WPF trên Windows thật.

## Kiểm tra lại

Các bảng JSON trong thư mục này ghi kết quả đo trên dữ liệu giả lập. Bộ thử đối chứng dùng TASK_VM_INFO.phys_footprint và ledger_phys_footprint_peak. Để so sánh lại hai bản, cần thư mục mã nguồn Mac 1.1 làm đầu vào. Hai lệnh đo so sánh chạy trong phiên macOS không có WindowServer.

~~~sh
bash Mac/measure-session.sh 60
python3 Mac/measure-memory.py --before ../NghiMat-Source-1.1/Mac --output /tmp/NghiMat-RAM --trials 5
python3 Mac/measure-memory.py --before ../NghiMat-Source-1.1/Mac --output /tmp/NghiMat-RAM --cycles 100 --trials 3
python3 Mac/storage-comparison.py --before ../NghiMat-Source-1.1/Mac --output /tmp/NghiMat-RAM/storage.json
~~~

Công cụ đo chạy riêng rồi tự thoát. Ứng dụng đã cài không ghi thêm nhật ký RAM nền.
