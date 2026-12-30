# Đối chiếu Nghỉ Mắt 1.3 · mã 6.3.0

| Phạm vi | Windows | Cách xác minh |
|---|---|---|
| Ba lịch mặc định | Data.cs, Engine.cs, TimerState.cs | Nhóm K so sánh từng pha của sáu phiên theo Shared/rhythms.json |
| Gập máy, đóng mở, khóa | Windows.cs, Engine.cs | Nhóm E, J, K thử tín hiệu lặp, mất tín hiệu, chờ mở khóa, đặt lại và giữ tạm dừng |
| Bảo toàn dữ liệu | Data.cs, Exchange.cs | Nhóm F, K, L thử ghi tăng dần, gộp lặp sau sự cố, lịch sử bị lỗi, hai lần không ghi được, nhập và xuất, gộp lặp |
| Khôi phục trạng thái | TimerState.cs, Desktop.cs | Nhóm D, K thử hoãn, tạm dừng, nghỉ giữa phiên, nghỉ dài, chờ thủ công |
| Giao diện, chuông | Views.cs, Preferences.cs, Glance.cs, Chime.cs | Nhóm G đến J. Bản kiểm thử đầy đủ chỉ chạy trên Windows. Ảnh WPF ghi vào thư mục Results |
| Thống kê và hẹn giờ | ActivitySheet.cs, Exchange.cs, TimerState.cs | Nhóm M đối chiếu tỷ lệ hoàn tất, thời gian còn lại, ngủ máy và tiếp tục sớm |
| Hồi quy 5.0.1 | TimerState.cs, Engine.cs, Exchange.cs, Data.cs | Nhóm N tái hiện lỗi ghi khi tạm dừng 4/6, khóa và thức máy, hết ngày giữa phiên, nhập dở, hỏng một ngày, đổi lịch thất bại và CSV 12 cột |
| Khóa màn hình 5.0.2 | Engine.cs, TimerState.cs, Desktop.cs, Windows.cs | Nhóm P tái hiện khóa khi nghỉ 4/6, màn hình sáng hoặc tắt, gập và ngủ, bật lại trong lúc khóa, tắt quy tắc và hẹn giờ |
| Giao diện 6.0.0 | Glance.cs, Views.cs, ActivitySheet.cs, Preferences.cs | Nhóm Q đối chiếu tiến độ từng nửa phiên, hướng dẫn hai bước, số liệu tuần, tổng nghỉ chu kỳ và đặt lại khi khóa. Nhóm G–J bổ sung ảnh khi chạy trên Windows. |
| Đồng hồ và ảnh nền 6.1.0 | TimerState.cs, Engine.cs, Views.cs, Glance.cs, Desktop.cs | Nhóm R kiểm tra nhãn, giờ dự kiến, lớp ảnh theo thời gian và cỡ ảnh. Các ca R WPF kiểm tra ảnh thực sau giải mã, đổi cảnh, ẩn và mở lại. |
| Vị trí thông báo 6.3.0 | Engine.cs, Preferences.cs, Views.cs, Desktop.cs, Windows.cs | Năm vị trí, chuyển đổi màn hình, lời chào ba giây, kiểm tra thanh nhỏ và trạng thái đã lưu |
| Bộ nhớ 6.2.0 | Data.cs, Exchange.cs, Engine.cs, TimerState.cs, Desktop.cs | Nhóm S kiểm tra dữ liệu cũ, tệp bị cắt, dòng lỗi, giờ lùi, ranh giới tháng và nhãn khay. CheckCore --memory đo riêng phần lịch sử. |
| Bộ cài | Program.cs, integration.ps1 | Dùng tài khoản thử riêng trong thư mục tạm. Xác minh lối tắt, lỗi dừng, lỗi cập nhật, tự chạy và gỡ |

CheckCore chạy mã nguồn chung trên .NET 10, bỏ qua các khối cần WPF. Cần chạy thêm Build.cmd, Test.cmd, audit.ps1, integration.ps1 và smoke.ps1 trên Windows x64. Kiểm tra thực tế trên laptop gồm gập nhanh khi có màn hình ngoài, mở khóa, khởi động lại sau khi cập nhật, chuông và bàn phím. Không coi kết quả của bản cũ là xác nhận cho 6.2.0.

Trên Windows, lệnh `NghiMat.exe diagnose` ghi Working set và Private bytes của tiến trình giao diện. Để đo trước và sau, dùng cùng máy, mức DPI, lịch, nền và trạng thái cửa sổ. So sánh riêng khi chạy nền, lúc nghỉ và sau khi đóng. Kích thước ảnh giải mã chỉ phản ánh phần điểm ảnh, không cho biết tổng RAM hoặc mức giảm của tiến trình.

Bản Windows không tự đồng bộ qua mạng. Dùng chuyển tệp JSON để gộp lịch sử. Thời gian có thể chênh do tín hiệu phần cứng, múi giờ hoặc trình điều khiển. Không sao chép các tệp cài đặt hệ điều hành này sang hệ điều hành kia.
