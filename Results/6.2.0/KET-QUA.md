# Nghỉ Mắt 1.2 · mã 6.2.0

## Kết quả ngày 30/12/2026

Bản này tập trung giảm bộ nhớ trong lúc chạy nền và khi xem dữ liệu nhiều năm. Lịch nghỉ, cách phát chuông, quy tắc đặt lại phiên khi khóa máy và lựa chọn đồng hồ được giữ nguyên.

| Hạng mục | Kết quả | Phạm vi |
|---|---:|---|
| Kiểm tra Swift | 649 đạt | Mô hình thời gian, cảm biến, lưu trữ, nhập và xuất, âm báo và giao diện |
| Cài đặt | 31 đạt | Hồ sơ tạm, kể cả cài lỗi, hoàn nguyên, chốt dữ liệu và dọn bản cũ |
| Cửa sổ | 24 đạt | Màn hình và thanh menu mô phỏng, cửa sổ AppKit thật |
| Đồng hồ | 10 đạt | Đọc lại ảnh ở hai nhịp liên tiếp cho 5 vị trí, đồng thời đếm thông báo thay đổi |
| Kết xuất | 35 ảnh | Bản chạy độc lập vẽ cả điều khiển AppKit. Bản .app khi chạy không có phiên đồ họa xuất 34 ảnh |
| Windows CheckCore | 522 đạt | Chạy trên .NET 10 cho Mac. Đã biên dịch và kiểm tra tệp PE x64. Chưa chạy WPF hay bộ cài trên Windows thật |
| Quy tắc phát hành | 9 đạt | Kiểm tra nhãn, lịch sử và cách xuất bản |

Chạy lệnh `python3 Mac/test-views.py` trong phiên macOS không có WindowServer để kiểm tra lại 36 trường hợp giao diện trong RAM-views.txt. Cả hai lượt mở rồi đóng Cài đặt đều giải phóng giao diện sau khi hàng đợi chính xử lý xong. Bộ thử dùng vùng hiển thị 1.470 × 900 và nút thanh menu thay thế. Không ép máy người dùng ngủ, gập nắp hoặc khóa màn hình để chạy thử. Kiểm tra khóa máy và nắp sử dụng chuỗi tín hiệu mô phỏng.

## Cơ chế

- Lời nhắc giữa phiên trên Mac dùng điều khiển AppKit. Khi đóng bảng, các nút ngắt liên kết hành động và ứng dụng giải phóng giao diện. Bảng lớn và Cài đặt vẫn dùng SwiftUI.
- Chỉ thành phần đang hiển thị thời gian hoặc dữ liệu cảm biến nhận nhịp cập nhật tương ứng. Biểu đồ điều chỉnh cột hiện tại, tính lại cả dãy khi đổi ngày, đổi giai đoạn hoặc nhập dữ liệu. Cảm biến vẫn được kiểm tra khi đóng bảng.
- Biểu tượng mắt trên thanh menu được vẽ bằng đường cong. Dạng sóng được đọc từ các tệp WAV đi kèm. Kiểm tra riêng 126 cột của ba chuông cho kết quả giống từng giá trị cũ. Chức năng phát vẫn dùng AVAudioPlayer.
- Hai kho SQLite vẫn được đọc và kiểm tra độc lập. Ứng dụng tái sử dụng các dòng trùng nhau trong bộ nhớ, tách riêng khi phát hiện khác biệt. Có thêm thử nghiệm mất đoạn ở giữa và cuối cùng với trường hợp khác lý do ghi nhận.
- Trên Windows, ứng dụng đọc tệp lịch sử thông thường từ luồng dữ liệu, chỉ tạo chi tiết từng dòng khi dùng đến và tránh giữ bảng tra trùng suốt phiên.

Số đo trong điều kiện đối chứng và giới hạn của phép thử nằm trong RAM.md. Dữ liệu tổng hợp của lõi C# nằm trong Windows.md. Các tệp kết quả không chứa lịch sử công việc của người dùng.
