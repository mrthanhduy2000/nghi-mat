# Nghỉ Mắt 1.2 · Windows x64 · mã 6.2.0

**522 ca đạt, 0 ca lỗi** trong CheckCore chạy trên macOS arm64. Biên dịch chéo WPF thành công bằng Microsoft .NET SDK 10.0.405, đã đối chiếu SHA-512 của SDK với thông tin phát hành từ Microsoft. Đã kiểm tra tài nguyên phiên bản PE32+ x64 bằng `verify_release.py` và đối chiếu toàn bộ thư mục mã nguồn dùng để biên dịch với bản phát hành.

NghiMat.exe có 80.411.661 byte. SHA-256 là `3668900e1df34d590892e18d1c7cd3999c35b4838240491dc5cdc5e02c5b0222`.

## Bộ nhớ khi xử lý 100.000 đoạn làm việc

Đây là kết quả đo riêng phần xử lý dữ liệu viết bằng C# trên Mac. **Chưa đo tổng RAM của ứng dụng chạy trên Windows**. Giao diện WPF, chuông, dịch vụ nền, cài đặt và cảm biến cần được kiểm tra trên Windows x64.

| Chỉ số | Bản 1.1 (byte) | Bản 1.2 (byte) | Mức giảm |
|---|---:|---:|---:|
| Bộ nhớ .NET còn giữ sau khi nạp | 20.238.784 | 3.162.576 | 84,4% |
| Cấp phát khi nạp | 127.179.224 | 37.289.656 | 70,7% |
| Cấp phát khi tính ba kỳ thống kê | 26.948.080 | 55.592 | 99,8% |
| Cấp phát khi tạo CSV | 27.466.408 | 1.107.536 | 96,0% |
| Cấp phát khi ghi và kiểm tra tệp gộp | 64.328.048 | 4.080.472 | 93,7% |

Mỗi ô là trung vị của ba lần chạy trong tiến trình mới ở cấu hình Release, dùng cùng máy, bộ dữ liệu giả lập và phép đo. Mỗi đoạn kéo dài 20 phút, bắt đầu cách nhau 30 phút, cùng lý do “Đủ phiên”. Dữ liệu kết thúc trước trưa UTC ngày 01/12/2026. Cả hai bản đều đọc đủ 100.000 đoạn, báo 326, 1.430 và 16.070 phiên trong ba kỳ, xuất CSV 68.880 ký tự và ghi lại tệp có cùng SHA-256 với dữ liệu đầu vào. Kết quả có thể thay đổi theo múi giờ, máy và nội dung lịch sử.

- Dòng đầu là chênh lệch `GC.GetTotalMemory(true)` trước và sau khi nạp. Bài thử giữ đối tượng lịch sử còn hoạt động và yêu cầu .NET thu gom rác trước khi đo. Ứng dụng chạy thật để .NET tự thu gom.
- Bốn dòng còn lại đo byte cấp phát cộng dồn trên luồng kiểm thử qua `GC.GetAllocatedBytesForCurrentThread()`. Không cộng các dòng với nhau hoặc dùng chúng để suy ra RAM đỉnh.
- Để chạy lại, mở thư mục Windows và dùng `dotnet run -c Release --project CheckCore -- --memory`. Khi đối chiếu bản 1.1, dùng cùng hai tệp Program.cs và Memory.cs trong CheckCore của bản 1.2 với mã nguồn lõi 1.1.
- Trên Windows x64, chạy `smoke.ps1` ở từng bản và so sánh Working set và Private bytes của tiến trình giao diện trong cùng trạng thái. Dùng cùng lịch, hình nền và mật độ điểm ảnh. Trình cài đặt, chế độ tự chạy và gỡ cài đặt có bài kiểm tra riêng trong `integration.ps1`.

## Nhật ký CheckCore

30/12/2026 14:49:18

| Ca và thao tác | Mong đợi | Thực tế | Kết quả |
|---|---|---|---|
| A mở máy | (-3, 5) | (-3, 5) | PASS |
| A t5 | (3, 1200) | (3, 1200) | PASS |
| R không có nghỉ giữa phiên | Đang làm việc | Đang làm việc | PASS |
| A t1205 | (-1, 3) | (-1, 3) | PASS |
| A t1208 | (0, 20) | (0, 20) | PASS |
| A t1228 | (1, 20) | (1, 20) | PASS |
| A t1248 | (3, 1200) | (3, 1200) | PASS |
| A vòng 1 | (1200000, 1, 1) | (1200000, 1, 1) | PASS |
| A vòng 2 | (2400000, 2, 2) | (2400000, 2, 2) | PASS |
| A chờ 600 giây | (4, 0) | (4, 0) | PASS |
| A mở lại | (4, 0) | (4, 0) | PASS |
| A Enter kép | (3, 1198) | (3, 1198) | PASS |
| B 1/7/13 | (0, 7) | (0, 7) | PASS |
| B chuyển bước % | 35 | 35 | PASS |
| B chờ | (4, 0) | (4, 0) | PASS |
| B W120 | 120:00 | 120:00 | PASS |
| B F300 | 05:00 | 05:00 | PASS |
| B C300 | 05:00 | 05:00 | PASS |
| B ô W [] | 0 | 0 | PASS |
| B ô W [0] | 0 | 0 | PASS |
| B ô W [121] | 0 | 0 | PASS |
| B ô W [-1] | 0 | 0 | PASS |
| B ô W [1.5] | 0 | 0 | PASS |
| B ô W [a] | 0 | 0 | PASS |
| B ô W [ ] | 0 | 0 | PASS |
| B ô W [0001] | 0 | 0 | PASS |
| B ô W [１] | 0 | 0 | PASS |
| B F301 | 0 | 0 | PASS |
| B C301 | 0 | 0 | PASS |
| B trim | 20 | 20 | PASS |
| B lỗi ghi | (False, 1190, 0) | (False, 1190, 0) | PASS |
| C 8+12 | (1200000, 1, 2) | (1200000, 1, 2) | PASS |
| C hoãn | (3, 300) | (3, 300) | PASS |
| C hết hoãn | (-1, 3) | (-1, 3) | PASS |
| C giữ phiên đủ | (1500000, 1, 3) | (1500000, 1, 3) | PASS |
| C nghỉ sớm | (480000, 0, 1) | (480000, 0, 1) | PASS |
| D pause/resume pha -2 | (-2, 0) | (-2, 0) | PASS |
| D restart pause -2 | (True, -2, 0) | (True, -2, 0) | PASS |
| D đổi thời lượng -2 | (3, 120) | (3, 120) | PASS |
| D lưu khi pause -2 | (False, 3, 1200) | (False, 3, 1200) | PASS |
| D pause/resume pha -3 | (-2, 5) | (-2, 5) | PASS |
| D restart pause -3 | (True, -3, 5) | (True, -3, 5) | PASS |
| D đổi thời lượng -3 | (3, 120) | (3, 120) | PASS |
| D lưu khi pause -3 | (False, 3, 1200) | (False, 3, 1200) | PASS |
| D pause/resume pha 3 | (3, 1192) | (3, 1192) | PASS |
| D restart pause 3 | (True, 3, 1192) | (True, 3, 1192) | PASS |
| D đổi thời lượng 3 | (3, 120) | (3, 120) | PASS |
| D lưu khi pause 3 | (False, 3, 1200) | (False, 3, 1200) | PASS |
| D pause/resume pha -1 | (-1, 1) | (-1, 1) | PASS |
| D restart pause -1 | (True, -1, 1) | (True, -1, 1) | PASS |
| D đổi thời lượng -1 | (3, 120) | (3, 120) | PASS |
| D lưu khi pause -1 | (False, 3, 1200) | (False, 3, 1200) | PASS |
| D pause/resume pha 0 | (0, 15) | (0, 15) | PASS |
| D restart pause 0 | (True, 0, 15) | (True, 0, 15) | PASS |
| D đổi thời lượng 0 | (3, 120) | (3, 120) | PASS |
| D lưu khi pause 0 | (False, 3, 1200) | (False, 3, 1200) | PASS |
| D pause/resume pha 1 | (1, 14) | (1, 14) | PASS |
| D restart pause 1 | (True, 1, 14) | (True, 1, 14) | PASS |
| D đổi thời lượng 1 | (3, 120) | (3, 120) | PASS |
| D lưu khi pause 1 | (False, 3, 1200) | (False, 3, 1200) | PASS |
| D pause/resume pha 4 | (4, 0) | (4, 0) | PASS |
| D restart pause 4 | (True, 4, 0) | (True, 4, 0) | PASS |
| D đổi thời lượng 4 | (3, 120) | (3, 120) | PASS |
| D lưu khi pause 4 | (False, 3, 1200) | (False, 3, 1200) | PASS |
| D hiện lại | (-1, 1) | (-1, 1) | PASS |
| D bỏ báo | (3, 1200) | (3, 1200) | PASS |
| D bật lại | (3, 1200) | (3, 1200) | PASS |
| D lưu trước hạn 1ms | (1199999, 0, 1) | (1199999, 0, 1) | PASS |
| D auto=True loop=True pause=True vòng thêm | (3, 5) | (3, 5) | PASS |
| D auto=True loop=True pause=True | (True, 3, 1192) | (True, 3, 1192) | PASS |
| D auto=True loop=True pause=True tổng | (8000, 0, 1) | (8000, 0, 1) | PASS |
| D auto=True loop=True pause=False vòng thêm | (3, 5) | (3, 5) | PASS |
| D auto=True loop=True pause=False | (False, 3, 1192) | (False, 3, 1192) | PASS |
| D auto=True loop=True pause=False tổng | (8000, 0, 1) | (8000, 0, 1) | PASS |
| D auto=True loop=False pause=True | (True, 3, 1192) | (True, 3, 1192) | PASS |
| D auto=True loop=False pause=True tổng | (8000, 0, 1) | (8000, 0, 1) | PASS |
| D auto=True loop=False pause=False | (False, 3, 1192) | (False, 3, 1192) | PASS |
| D auto=True loop=False pause=False tổng | (8000, 0, 1) | (8000, 0, 1) | PASS |
| D auto=False loop=True pause=True vòng thêm | (3, 5) | (3, 5) | PASS |
| D auto=False loop=True pause=True | (True, 3, 1192) | (True, 3, 1192) | PASS |
| D auto=False loop=True pause=True tổng | (8000, 0, 1) | (8000, 0, 1) | PASS |
| D auto=False loop=True pause=False vòng thêm | (3, 5) | (3, 5) | PASS |
| D auto=False loop=True pause=False | (False, 4, 0) | (False, 4, 0) | PASS |
| D auto=False loop=True pause=False tổng | (8000, 0, 1) | (8000, 0, 1) | PASS |
| D auto=False loop=False pause=True | (True, 3, 1192) | (True, 3, 1192) | PASS |
| D auto=False loop=False pause=True tổng | (8000, 0, 1) | (8000, 0, 1) | PASS |
| D auto=False loop=False pause=False | (False, 4, 0) | (False, 4, 0) | PASS |
| D auto=False loop=False pause=False tổng | (8000, 0, 1) | (8000, 0, 1) | PASS |
| E lock | (8000, 0, 1) | (8000, 0, 1) | PASS |
| E unlock kép · giữ tiến độ | (3, 1190) | (3, 1190) | PASS |
| E ẩn chờ lock | False | False | PASS |
| E hiện chờ unlock | True | True | PASS |
| E off | (8000, 0, 1) | (8000, 0, 1) | PASS |
| E on kép · giữ tiến độ | (3, 1190) | (3, 1190) | PASS |
| E ẩn chờ off | False | False | PASS |
| E hiện chờ on | True | True | PASS |
| E away | (8000, 0, 1) | (8000, 0, 1) | PASS |
| E back kép · giữ tiến độ | (3, 1190) | (3, 1190) | PASS |
| E ẩn chờ away | False | False | PASS |
| E hiện chờ back | True | True | PASS |
| E ngủ khi pause | (True, 1200) | (True, 1200) | PASS |
| E thức còn khóa | (-2, 0) | (-2, 0) | PASS |
| E bỏ chờ | (-3, 5) | (-3, 5) | PASS |
| E HDMI nắp đóng | (8000, 0, 1) | (8000, 0, 1) | PASS |
| E dội | (-2, 0) | (-2, 0) | PASS |
| E mở | (-3, 5) | (-3, 5) | PASS |
| E bỏ mẫu cũ | (-2, 0) | (-2, 0) | PASS |
| E thiếu màn tích hợp | (-2, 0) | (-2, 0) | PASS |
| E fallback | (-3, 5) | (-3, 5) | PASS |
| E gap 26s | (8000, 0, 1) | (8000, 0, 1) | PASS |
| E gap báo lại | (-3, 5) | (-3, 5) | PASS |
| E lưu khi tắt | (3, 1200) | (3, 1200) | PASS |
| F 23:55 → 00:15 | 900000/0,300000/0 | 900000/0,300000/0 | PASS |
| F sang ngày | True | True | PASS |
| F CSV BOM CRLF | True | True | PASS |
| F báo cáo live | (8000, 0, 0) | (8000, 0, 0) | PASS |
| F crash checkpoint | (15000, 0, 1) | (15000, 0, 1) | PASS |
| F checkpoint trùng | (15000, 0, 1) | (15000, 0, 1) | PASS |
| F giữ JSON lỗi | (bad, True, True) | (bad, True, True) | PASS |
| F đổi giờ | (10000, 0, 1) | (10000, 0, 1) | PASS |
| F giới hạn nhận diện | (80, 20) | (80, 20) | PASS |
| D auto trong pause | True | True | PASS |
| D tiếp tục sau đổi auto | (3, 1200) | (3, 1200) | PASS |
| D auto khi chờ | (3, 1200) | (3, 1200) | PASS |
| D nghỉ khi pause | (-1, 3) | (-1, 3) | PASS |
| D không hoãn khi pause | (-1, 3) | (-1, 3) | PASS |
| D mở lại pause hoãn | (3, 295) | (3, 295) | PASS |
| D đếm lại khi pause | (3, 1200) | (3, 1200) | PASS |
| D clamp âm | (3, 0) | (3, 0) | PASS |
| D clamp lớn | (3, 1200) | (3, 1200) | PASS |
| D pause hỏng | (3, 1200) | (3, 1200) | PASS |
| D mở lại từ thử | (3, 1192) | (3, 1192) | PASS |
| D giữ pause chờ sau thử | (True, 4, True) | (True, 4, True) | PASS |
| D lưu xóa thử và pause | (4, 0) | (4, 0) | PASS |
| D chặn hoãn khi đang làm | (3, 892) | (3, 892) | PASS |
| D hoãn từ menu tổng | (308000, 0, 0) | (308000, 0, 0) | PASS |
| E gap âm | (-3, 5) | (-3, 5) | PASS |
| E chỉ bật màn hình | (-2, 0) | (-2, 0) | PASS |
| E resume lặp | (-3, 1) | (-3, 1) | PASS |
| E khóa ngắn về phiên đầu | (3, 1200) | (3, 1200) | PASS |
| F đúng 00:00 hôm nay | (0, 0, 1) | (0, 0, 1) | PASS |
| F 24:00 ngày trước | 1 | 1 | PASS |
| F lịch sử rỗng | True | True | PASS |
| F bỏ checkpoint quá dài | (0, 0, 0) | (0, 0, 0) | PASS |
| F lỗi ghi giữ checkpoint | (True, Ứng dụng khởi động lại) | (True, Ứng dụng khởi động lại) | PASS |
| F floor tổng | True | True | PASS |
| F flush 25s | (33000, 0, 1) | (33000, 0, 1) | PASS |
| F flush 26s | (8000, 0, 1) | (8000, 0, 1) | PASS |
| P khóa khi nghỉ · sáng · trước | (4/6, 0, 23, 4) | (4/6, 0, 23, 4) | PASS |
| P khóa khi nghỉ · sáng · ẩn cửa sổ | (1/6, False, False, 0) | (1/6, False, False, 0) | PASS |
| P khóa khi nghỉ · sáng · giữ lịch sử | (4, 4800000, 7, 1) | (4, 4800000, 7, 1) | PASS |
| P khóa khi nghỉ · sáng · chỉ đặt lại một lần | 1 | 1 | PASS |
| P khóa khi nghỉ · sáng · sau | (1/6, 3, 600, False) | (1/6, 3, 600, False) | PASS |
| P khóa khi nghỉ · sáng · khóa mới sau khi mở | 2 | 2 | PASS |
| P khóa khi nghỉ · tắt trước · trước | (4/6, 0, 23, 4) | (4/6, 0, 23, 4) | PASS |
| P khóa khi nghỉ · tắt trước · ẩn cửa sổ | (1/6, False, False, 0) | (1/6, False, False, 0) | PASS |
| P khóa khi nghỉ · tắt trước · giữ lịch sử | (4, 4800000, 7, 1) | (4, 4800000, 7, 1) | PASS |
| P khóa khi nghỉ · tắt trước · chỉ đặt lại một lần | 1 | 1 | PASS |
| P khóa khi nghỉ · tắt trước · sau | (1/6, 3, 600, False) | (1/6, 3, 600, False) | PASS |
| P khóa khi nghỉ · tắt trước · khóa mới sau khi mở | 2 | 2 | PASS |
| P khóa khi nghỉ · tắt sau · trước | (4/6, 0, 23, 4) | (4/6, 0, 23, 4) | PASS |
| P khóa khi nghỉ · tắt sau · ẩn cửa sổ | (1/6, False, False, 0) | (1/6, False, False, 0) | PASS |
| P khóa khi nghỉ · tắt sau · giữ lịch sử | (4, 4800000, 7, 1) | (4, 4800000, 7, 1) | PASS |
| P khóa khi nghỉ · tắt sau · chỉ đặt lại một lần | 1 | 1 | PASS |
| P khóa khi nghỉ · tắt sau · sau | (1/6, 3, 600, False) | (1/6, 3, 600, False) | PASS |
| P khóa khi nghỉ · tắt sau · khóa mới sau khi mở | 2 | 2 | PASS |
| P khóa khi nghỉ · gập và ngủ · trước | (4/6, 0, 23, 4) | (4/6, 0, 23, 4) | PASS |
| P khóa khi nghỉ · gập và ngủ · ẩn cửa sổ | (1/6, False, False, 0) | (1/6, False, False, 0) | PASS |
| P khóa khi nghỉ · gập và ngủ · giữ lịch sử | (4, 4800000, 7, 1) | (4, 4800000, 7, 1) | PASS |
| P khóa khi nghỉ · gập và ngủ · chỉ đặt lại một lần | 1 | 1 | PASS |
| P khóa khi nghỉ · gập và ngủ · sau | (1/6, 3, 600, False) | (1/6, 3, 600, False) | PASS |
| P khóa khi nghỉ · gập và ngủ · khóa mới sau khi mở | 2 | 2 | PASS |
| P khóa khi nghỉ · khởi động lại · trước | (4/6, 0, 23, 4) | (4/6, 0, 23, 4) | PASS |
| P khóa khi nghỉ · khởi động lại · ẩn cửa sổ | (1/6, False, False, 0) | (1/6, False, False, 0) | PASS |
| P khóa khi nghỉ · khởi động lại · giữ lịch sử | (4, 4800000, 7, 1) | (4, 4800000, 7, 1) | PASS |
| P khóa khi nghỉ · khởi động lại · chỉ đặt lại một lần | 1 | 1 | PASS |
| P khóa khi nghỉ · khởi động lại · sau | (1/6, 3, 600, False) | (1/6, 3, 600, False) | PASS |
| P khóa khi nghỉ · khởi động lại · khóa mới sau khi mở | 2 | 2 | PASS |
| P khóa khi giữa phiên | (1/6, 3, 600, False, False, -1) | (1/6, 3, 600, False, False, -1) | PASS |
| P giữ số lượt khi giữa phiên | (0, 0, 600000) | (0, 0, 600000) | PASS |
| P khóa khi báo trước | (1/6, 3, 600, False, False, -1) | (1/6, 3, 600, False, False, -1) | PASS |
| P giữ số lượt khi báo trước | (1, 1, 1200000) | (1, 1, 1200000) | PASS |
| P khóa khi hoãn | (1/6, 3, 600, False, False, -1) | (1/6, 3, 600, False, False, -1) | PASS |
| P giữ số lượt khi hoãn | (1, 1, 1217000) | (1, 1, 1217000) | PASS |
| P khóa khi chờ thủ công | (1/6, 3, 600, False, False, -1) | (1/6, 3, 600, False, False, -1) | PASS |
| P giữ số lượt khi chờ thủ công | (1, 2, 1200000) | (1, 2, 1200000) | PASS |
| P khóa khi nghỉ dài | (1/6, 3, 600, False, False, -1) | (1/6, 3, 600, False, False, -1) | PASS |
| P giữ số lượt khi nghỉ dài | (6, 11, 7200000) | (6, 11, 7200000) | PASS |
| P khóa khi tạm dừng | (1/6, 3, 600, False, True, 1796873841000) | (1/6, 3, 600, False, True, 1796873841000) | PASS |
| P giữ số lượt khi tạm dừng | (1, 1, 1321000) | (1, 1, 1321000) | PASS |
| P rời phiên chưa phải khóa | (4/6, 0, 23) | (4/6, 0, 23) | PASS |
| P giữ lựa chọn tắt đặt lại khi khóa | (4/6, 0, 23) | (4/6, 0, 23) | PASS |
| P bật ứng dụng khi đã khóa không tính đủ lượt nghỉ | (1/6, False, 4, 7, 1) | (1/6, False, 4, 7, 1) | PASS |
| P khởi động lại khi vẫn khóa chỉ đặt lại một lần | 1 | 1 | PASS |
| P bỏ hẳn cửa sổ cũ sau lần mở khóa | (1/6, False, 600) | (1/6, False, 600) | PASS |
| P không tự chạy khi vẫn khóa dù hết hẹn | (1/6, True, 600) | (1/6, True, 600) | PASS |
| P hết hẹn sau mở khóa | (1/6, False, 600) | (1/6, False, 600) | PASS |
| Q tuần trống | (7, 0, 0) | (7, 0, 0) | PASS |
| Q đúng 7 ngày địa phương | (6, 10/12/2026) | (6, 10/12/2026) | PASS |
| R giờ dự kiến · phiên mới | Nghỉ giữa phiên lúc 10:10:00 | Nghỉ giữa phiên lúc 10:10:00 | PASS |
| R đồng hồ · phiên mới | Nửa đầu phiên | Nửa đầu phiên | PASS |
| Q phiên mới | (Phiên 1/6, 0) | (Phiên 1/6, 0) | PASS |
| Q một phần tư | 0,25 | 0,25 | PASS |
| Q thời gian đang chạy | (300000, 300000, 0) | (300000, 300000, 0) | PASS |
| R giờ dự kiến · giữ tiến độ khi dừng |  |  | PASS |
| R đồng hồ · giữ tiến độ khi dừng | Đã tạm dừng | Đã tạm dừng | PASS |
| Q giữ tiến độ khi dừng | 0,25 | 0,25 | PASS |
| R giờ dự kiến · giữa phiên | Bắt đầu nửa sau lúc 10:10:30 | Bắt đầu nửa sau lúc 10:10:30 | PASS |
| R đồng hồ · giữa phiên | Nghỉ giữa phiên | Nghỉ giữa phiên | PASS |
| Q giữa phiên | (Giữa phiên 1/6, 0,5) | (Giữa phiên 1/6, 0,5) | PASS |
| R giờ dự kiến · ba phần tư | Báo trước lúc 10:20:30 | Báo trước lúc 10:20:30 | PASS |
| R đồng hồ · ba phần tư | Nửa sau phiên | Nửa sau phiên | PASS |
| Q ba phần tư | 0,75 | 0,75 | PASS |
| Q đầu nghỉ 30 giây | (Sau phiên 1/6, 1, Bước 1/2, True) | (Sau phiên 1/6, 1, Bước 1/2, True) | PASS |
| Q sau 10 giây | (Bước 2/2, False) | (Bước 2/2, False) | PASS |
| R giờ dự kiến · chờ bắt đầu |  |  | PASS |
| R đồng hồ · chờ bắt đầu | Đã nghỉ xong | Đã nghỉ xong | PASS |
| Q chờ bắt đầu | (Sắp tới phiên 2/6, 0) | (Sắp tới phiên 2/6, 0) | PASS |
| Q nghỉ sớm không ghi đủ phiên | (Phiên 2/6, 0) | (Phiên 2/6, 0) | PASS |
| Q khóa khi nghỉ xóa tiến độ | (Phiên 1/6, 0) | (Phiên 1/6, 0) | PASS |
| Q khóa giữ tổng 7 ngày | (1, 1200000) | (1, 1200000) | PASS |
| Q lịch 5 phiên, 2 nghỉ vừa, 1 dài | 1560 | 1560 | PASS |
| R ảnh ban ngày | (True, False) | (True, False) | PASS |
| R ảnh chạng vạng | (True, True) | (True, True) | PASS |
| R ảnh ban đêm | (False, True) | (False, True) | PASS |
| R nền trơn và tương phản cao | (False, False) | (False, False) | PASS |
| R kích thước ảnh đồng hồ | 423 | 423 | PASS |
| R kích thước ảnh giờ nghỉ | 921 | 921 | PASS |
| R kích thước ảnh mẫu | 129 | 129 | PASS |
| R kích thước ảnh cột dọc | 936 | 936 | PASS |
| K lịch mặc định | Đang phục hồi | Đang phục hồi | PASS |
| K số lịch đối chiếu | 3 | 3 | PASS |
| K Đang phục hồi | (20, 20) | (20, 20) | PASS |
| Q tổng nghỉ trong lịch Đang phục hồi | 1440 | 1440 | PASS |
| K Đang phục hồi 1/6 bắt đầu | (3, 1/6) | (3, 1/6) | PASS |
| K Đang phục hồi 1/6 giữa | (5, 1/6, 20) | (5, 1/6, 20) | PASS |
| K Đang phục hồi 1/6 nửa sau | (3, 1/6, 600) | (3, 1/6, 600) | PASS |
| K Đang phục hồi 1/6 báo | (-1, 1/6) | (-1, 1/6) | PASS |
| K Đang phục hồi 1/6 nghỉ | (0, 1/6, 30) | (0, 1/6, 30) | PASS |
| K Đang phục hồi 2/6 bắt đầu | (3, 2/6) | (3, 2/6) | PASS |
| K Đang phục hồi 2/6 giữa | (5, 2/6, 20) | (5, 2/6, 20) | PASS |
| K Đang phục hồi 2/6 nửa sau | (3, 2/6, 600) | (3, 2/6, 600) | PASS |
| K Đang phục hồi 2/6 báo | (-1, 2/6) | (-1, 2/6) | PASS |
| K Đang phục hồi 2/6 nghỉ | (0, 2/6, 30) | (0, 2/6, 30) | PASS |
| K Đang phục hồi 3/6 bắt đầu | (3, 3/6) | (3, 3/6) | PASS |
| K Đang phục hồi 3/6 giữa | (5, 3/6, 20) | (5, 3/6, 20) | PASS |
| K Đang phục hồi 3/6 nửa sau | (3, 3/6, 600) | (3, 3/6, 600) | PASS |
| K Đang phục hồi 3/6 báo | (-1, 3/6) | (-1, 3/6) | PASS |
| K Đang phục hồi 3/6 nghỉ | (0, 3/6, 300) | (0, 3/6, 300) | PASS |
| K Đang phục hồi 4/6 bắt đầu | (3, 4/6) | (3, 4/6) | PASS |
| K Đang phục hồi 4/6 giữa | (5, 4/6, 20) | (5, 4/6, 20) | PASS |
| K Đang phục hồi 4/6 nửa sau | (3, 4/6, 600) | (3, 4/6, 600) | PASS |
| K Đang phục hồi 4/6 báo | (-1, 4/6) | (-1, 4/6) | PASS |
| K Đang phục hồi 4/6 nghỉ | (0, 4/6, 30) | (0, 4/6, 30) | PASS |
| K Đang phục hồi 5/6 bắt đầu | (3, 5/6) | (3, 5/6) | PASS |
| K Đang phục hồi 5/6 giữa | (5, 5/6, 20) | (5, 5/6, 20) | PASS |
| K Đang phục hồi 5/6 nửa sau | (3, 5/6, 600) | (3, 5/6, 600) | PASS |
| K Đang phục hồi 5/6 báo | (-1, 5/6) | (-1, 5/6) | PASS |
| K Đang phục hồi 5/6 nghỉ | (0, 5/6, 30) | (0, 5/6, 30) | PASS |
| K Đang phục hồi 6/6 bắt đầu | (3, 6/6) | (3, 6/6) | PASS |
| K Đang phục hồi 6/6 giữa | (5, 6/6, 20) | (5, 6/6, 20) | PASS |
| K Đang phục hồi 6/6 nửa sau | (3, 6/6, 600) | (3, 6/6, 600) | PASS |
| K Đang phục hồi 6/6 báo | (-1, 6/6) | (-1, 6/6) | PASS |
| K Đang phục hồi 6/6 nghỉ | (0, 6/6, 900) | (0, 6/6, 900) | PASS |
| K tổng Đang phục hồi | (1440, 6, 7200000, 1/6) | (1440, 6, 7200000, 1/6) | PASS |
| K Bình thường | (20, 0) | (20, 0) | PASS |
| Q tổng nghỉ trong lịch Bình thường | 1320 | 1320 | PASS |
| K Bình thường 1/6 bắt đầu | (3, 1/6) | (3, 1/6) | PASS |
| K Bình thường 1/6 báo | (-1, 1/6) | (-1, 1/6) | PASS |
| K Bình thường 1/6 nghỉ | (0, 1/6, 30) | (0, 1/6, 30) | PASS |
| K Bình thường 2/6 bắt đầu | (3, 2/6) | (3, 2/6) | PASS |
| K Bình thường 2/6 báo | (-1, 2/6) | (-1, 2/6) | PASS |
| K Bình thường 2/6 nghỉ | (0, 2/6, 30) | (0, 2/6, 30) | PASS |
| K Bình thường 3/6 bắt đầu | (3, 3/6) | (3, 3/6) | PASS |
| K Bình thường 3/6 báo | (-1, 3/6) | (-1, 3/6) | PASS |
| K Bình thường 3/6 nghỉ | (0, 3/6, 300) | (0, 3/6, 300) | PASS |
| K Bình thường 4/6 bắt đầu | (3, 4/6) | (3, 4/6) | PASS |
| K Bình thường 4/6 báo | (-1, 4/6) | (-1, 4/6) | PASS |
| K Bình thường 4/6 nghỉ | (0, 4/6, 30) | (0, 4/6, 30) | PASS |
| K Bình thường 5/6 bắt đầu | (3, 5/6) | (3, 5/6) | PASS |
| K Bình thường 5/6 báo | (-1, 5/6) | (-1, 5/6) | PASS |
| K Bình thường 5/6 nghỉ | (0, 5/6, 30) | (0, 5/6, 30) | PASS |
| K Bình thường 6/6 bắt đầu | (3, 6/6) | (3, 6/6) | PASS |
| K Bình thường 6/6 báo | (-1, 6/6) | (-1, 6/6) | PASS |
| K Bình thường 6/6 nghỉ | (0, 6/6, 900) | (0, 6/6, 900) | PASS |
| K tổng Bình thường | (1320, 6, 7200000, 1/6) | (1320, 6, 7200000, 1/6) | PASS |
| K Khô mắt nhiều | (15, 20) | (15, 20) | PASS |
| Q tổng nghỉ trong lịch Khô mắt nhiều | 1500 | 1500 | PASS |
| K Khô mắt nhiều 1/6 bắt đầu | (3, 1/6) | (3, 1/6) | PASS |
| K Khô mắt nhiều 1/6 giữa | (5, 1/6, 20) | (5, 1/6, 20) | PASS |
| K Khô mắt nhiều 1/6 nửa sau | (3, 1/6, 450) | (3, 1/6, 450) | PASS |
| K Khô mắt nhiều 1/6 báo | (-1, 1/6) | (-1, 1/6) | PASS |
| K Khô mắt nhiều 1/6 nghỉ | (0, 1/6, 45) | (0, 1/6, 45) | PASS |
| K Khô mắt nhiều 2/6 bắt đầu | (3, 2/6) | (3, 2/6) | PASS |
| K Khô mắt nhiều 2/6 giữa | (5, 2/6, 20) | (5, 2/6, 20) | PASS |
| K Khô mắt nhiều 2/6 nửa sau | (3, 2/6, 450) | (3, 2/6, 450) | PASS |
| K Khô mắt nhiều 2/6 báo | (-1, 2/6) | (-1, 2/6) | PASS |
| K Khô mắt nhiều 2/6 nghỉ | (0, 2/6, 45) | (0, 2/6, 45) | PASS |
| K Khô mắt nhiều 3/6 bắt đầu | (3, 3/6) | (3, 3/6) | PASS |
| K Khô mắt nhiều 3/6 giữa | (5, 3/6, 20) | (5, 3/6, 20) | PASS |
| K Khô mắt nhiều 3/6 nửa sau | (3, 3/6, 450) | (3, 3/6, 450) | PASS |
| K Khô mắt nhiều 3/6 báo | (-1, 3/6) | (-1, 3/6) | PASS |
| K Khô mắt nhiều 3/6 nghỉ | (0, 3/6, 300) | (0, 3/6, 300) | PASS |
| K Khô mắt nhiều 4/6 bắt đầu | (3, 4/6) | (3, 4/6) | PASS |
| K Khô mắt nhiều 4/6 giữa | (5, 4/6, 20) | (5, 4/6, 20) | PASS |
| K Khô mắt nhiều 4/6 nửa sau | (3, 4/6, 450) | (3, 4/6, 450) | PASS |
| K Khô mắt nhiều 4/6 báo | (-1, 4/6) | (-1, 4/6) | PASS |
| K Khô mắt nhiều 4/6 nghỉ | (0, 4/6, 45) | (0, 4/6, 45) | PASS |
| K Khô mắt nhiều 5/6 bắt đầu | (3, 5/6) | (3, 5/6) | PASS |
| K Khô mắt nhiều 5/6 giữa | (5, 5/6, 20) | (5, 5/6, 20) | PASS |
| K Khô mắt nhiều 5/6 nửa sau | (3, 5/6, 450) | (3, 5/6, 450) | PASS |
| K Khô mắt nhiều 5/6 báo | (-1, 5/6) | (-1, 5/6) | PASS |
| K Khô mắt nhiều 5/6 nghỉ | (0, 5/6, 45) | (0, 5/6, 45) | PASS |
| K Khô mắt nhiều 6/6 bắt đầu | (3, 6/6) | (3, 6/6) | PASS |
| K Khô mắt nhiều 6/6 giữa | (5, 6/6, 20) | (5, 6/6, 20) | PASS |
| K Khô mắt nhiều 6/6 nửa sau | (3, 6/6, 450) | (3, 6/6, 450) | PASS |
| K Khô mắt nhiều 6/6 báo | (-1, 6/6) | (-1, 6/6) | PASS |
| K Khô mắt nhiều 6/6 nghỉ | (0, 6/6, 900) | (0, 6/6, 900) | PASS |
| K tổng Khô mắt nhiều | (1500, 6, 5400000, 1/6) | (1500, 6, 5400000, 1/6) | PASS |
| K hoãn dừng | (4/6, 179, True, True) | (4/6, 179, True, True) | PASS |
| K mở lại hoãn | (4/6, 179, True, True) | (4/6, 179, True, True) | PASS |
| K gập nắp | (1/6, 600, True, 4) | (1/6, 600, True, 4) | PASS |
| K khóa khi thử kết thúc thử và đặt lại | (True, False, 600) | (True, False, 600) | PASS |
| K tắt màn hình khi dừng | (True, 600) | (True, 600) | PASS |
| K khóa và tắt màn hình | (1/6, 600) | (1/6, 600) | PASS |
| K tắt quy tắc khóa | 583 | 583 | PASS |
| K nghỉ dài | (6/6, 0, 780) | (6/6, 0, 780) | PASS |
| K nâng cấp 61 giây | (6/6, 0, 719) | (6/6, 0, 719) | PASS |
| K mở lại khi dừng nghỉ | (6/6, 0, 719, True) | (6/6, 0, 719, True) | PASS |
| K tắt đặt lại khi khóa 181 giây | (0, 719) | (0, 719) | PASS |
| K hết nghỉ, chờ thủ công | (4, 1/6) | (4, 1/6) | PASS |
| K giữ giữa phiên | (5, 10) | (5, 10) | PASS |
| K giữ nửa sau | (3, 585, False) | (3, 585, False) | PASS |
| K lịch cũ | (True, 0, 0, True) | (True, 0, 0, True) | PASS |
| K không lưu lịch sai | False | False | PASS |
| K nhập tệp Mac | (2, 0) | (2, 0) | PASS |
| K nhập lại Mac | (0, 2) | (0, 2) | PASS |
| K xuất lại giữ số lượt | True | True | PASS |
| K lưu riêng bản lỗi | (1, True, True) | (1, True, True) | PASS |
| K giữ cả hai tệp hỏng | (BAD1, BAD2, 1) | (BAD1, BAD2, 1) | PASS |
| K phục hồi cả hai đoạn | (2, 140000) | (2, 140000) | PASS |
| L tệp gốc không đổi | (True, 1) | (True, 1) | PASS |
| L đọc lại phần bổ sung | 2 | 2 | PASS |
| L gộp đủ 128 đoạn bổ sung | (129, False) | (129, False) | PASS |
| L mở sau sự cố lúc gộp | 129 | 129 | PASS |
| L xuất JSON gồm cả phần bổ sung | (130, 0) | (130, 0) | PASS |
| L giữ hàng đợi khi lỗi ghi bổ sung | 2 | 2 | PASS |
| L phục hồi hàng đợi và không lặp | (132, False) | (132, False) | PASS |
| K nhập JSON | (2, 0) | (2, 0) | PASS |
| K không nhân đôi | (0, 2) | (0, 2) | PASS |
| K vòng xuất nhập | {"version":1,"rows":[{"start":1796871600000,"end":1796871660000,"reason":"D\u1EEBng"},{"start":1796871660000,"end":1796871740000,"reason":"D\u1EEBng"}],"breaks":{"since":"2026-12-30","days":{"2026-12-10":{"short":0,"medium":0,"long":0,"lunch":0,"midway":1}}},"actions":{"since":"2026-12-30","days":{"2026-12-10":{"snoozed":1,"skipped":0,"completed":0,"interrupted":0}}}} | {"version":1,"rows":[{"start":1796871600000,"end":1796871660000,"reason":"D\u1EEBng"},{"start":1796871660000,"end":1796871740000,"reason":"D\u1EEBng"}],"breaks":{"since":"2026-12-30","days":{"2026-12-10":{"short":0,"medium":0,"long":0,"lunch":0,"midway":1}}},"actions":{"since":"2026-12-30","days":{"2026-12-10":{"snoozed":1,"skipped":0,"completed":0,"interrupted":0}}}} | PASS |
| K từ chối tệp lỗi | (True, 2) | (True, 2) | PASS |
| K dữ liệu Mac sai ngày hoặc đoạn | (True, 2) | (True, 2) | PASS |
| K dữ liệu Mac sai ngày hoặc đoạn | (True, 2) | (True, 2) | PASS |
| K dữ liệu Mac sai ngày hoặc đoạn | (True, 2) | (True, 2) | PASS |
| M giai đoạn thống kê | 7 ngày,30 ngày,12 tháng | 7 ngày,30 ngày,12 tháng | PASS |
| M tỷ lệ hoàn tất và hoãn | (2, 1, 0, 1, 67%) | (2, 1, 0, 1, 67%) | PASS |
| M hẹn 15 phút qua mở lại | (True, 585, 1796872515000) | (True, 585, 1796872515000) | PASS |
| M không chạy khi ngủ 15 | (True, 600, 1796872515000) | (True, 600, 1796872515000) | PASS |
| M mở khi hẹn hết 15 | (False, 600, 1/6, True) | (False, 600, 1/6, True) | PASS |
| M hẹn 30 phút qua mở lại | (True, 585, 1796873415000) | (True, 585, 1796873415000) | PASS |
| M không chạy khi ngủ 30 | (True, 600, 1796873415000) | (True, 600, 1796873415000) | PASS |
| M mở khi hẹn hết 30 | (False, 600, 1/6, True) | (False, 600, 1/6, True) | PASS |
| M hẹn 60 phút qua mở lại | (True, 585, 1796875215000) | (True, 585, 1796875215000) | PASS |
| M không chạy khi ngủ 60 | (True, 600, 1796875215000) | (True, 600, 1796875215000) | PASS |
| M mở khi hẹn hết 60 | (False, 600, 1/6, True) | (False, 600, 1/6, True) | PASS |
| M tiếp tục đúng hạn | (False, 585, 15000) | (False, 585, 15000) | PASS |
| M tiếp tục sớm xóa hẹn | True | True | PASS |
| N ưu tiên bản tạm khi tệp chính cũ hơn | (4/6, 179, True, True, 1796877891000) | (4/6, 179, True, True, 1796877891000) | PASS |
| N dọn bản tạm sau khi sửa tệp chính | False | False | PASS |
| N máy thức sau khi mất tín hiệu ngủ lúc khóa | (1/6, 600) | (1/6, 600) | PASS |
| N tắt đặt lại, đứng giờ nghỉ khi thoát lúc máy khóa | (0, 25) | (0, 25) | PASS |
| N trừ giờ nghỉ khi thoát bình thường | (0, 20) | (0, 20) | PASS |
| N không cắt giữa phiên qua ngày False | (5, 5) | (5, 5) | PASS |
| N lịch đủ hai nửa khi sang ngày False | (1/6, 600, True) | (1/6, 600, True) | PASS |
| N không cắt giữa phiên qua ngày True | (5, 5) | (5, 5) | PASS |
| N lịch đủ hai nửa khi sang ngày True | (1/6, 600, True) | (1/6, 600, True) | PASS |
| N kết thúc thử khi đã sang ngày | (1/6, 600, True) | (1/6, 600, True) | PASS |
| N báo lỗi khi nhập history.json | True | True | PASS |
| N thử lại toàn bộ khi mở ứng dụng history.json | True | True | PASS |
| N nhập lại không lặp history.json | (0, 2) | (0, 2) | PASS |
| N báo lỗi khi nhập daily-counts.json | True | True | PASS |
| N thử lại toàn bộ khi mở ứng dụng daily-counts.json | True | True | PASS |
| N nhập lại không lặp daily-counts.json | (0, 2) | (0, 2) | PASS |
| N giữ đủ lượt nghỉ khi không ghi được | (1, 100%) | (1, 100%) | PASS |
| N giữ định dạng ngày quốc tế | 2026-12-10 | 2026-12-10 | PASS |
| N xuất cả đoạn đang chạy | (1, 0) | (1, 0) | PASS |
| N xuất không làm chốt phiên | (0, 10000) | (0, 10000) | PASS |
| N lý do thiếu từ tệp cũ | (1, 0) | (1, 0) | PASS |
| N không nhận đổi lịch khi lỗi lưu chu kỳ | (False, True, 535) | (False, True, 535) | PASS |
| N mở lại vẫn còn lịch cũ | (Dur { work = 20, far = 30, closed = 0, medium = 60, mediumMin = 5, longer = 120, longMin = 15, notice = 10, midpoint = 20, Profile = Đang phục hồi, Summary = Ngắn 30 giây · Vừa 5 phút · Dài 15 phút, Describe = Đang phục hồi · Giữa phiên 20 giây · Mỗi 20 phút nghỉ 30 giây · Mỗi 60 phút nghỉ 5 phút · Mỗi 120 phút nghỉ 15 phút · Báo trước 10 giây }, True, 535) | (Dur { work = 20, far = 30, closed = 0, medium = 60, mediumMin = 5, longer = 120, longMin = 15, notice = 10, midpoint = 20, Profile = Đang phục hồi, Summary = Ngắn 30 giây · Vừa 5 phút · Dài 15 phút, Describe = Đang phục hồi · Giữa phiên 20 giây · Mỗi 20 phút nghỉ 30 giây · Mỗi 60 phút nghỉ 5 phút · Mỗi 120 phút nghỉ 15 phút · Báo trước 10 giây }, True, 535) | PASS |
| N xuất CSV có cùng 12 cột với Mac | (12, True) | (12, True) | PASS |
| N CSV có nghỉ và hoãn đúng ngày | True | True | PASS |
| N CSV đủ cột khi thiếu số lượt | True | True | PASS |
| N từ chối tệp Mac không hợp lệ | (True, 2) | (True, 2) | PASS |
| N từ chối tệp Mac không hợp lệ | (True, 2) | (True, 2) | PASS |
| N từ chối tệp Mac không hợp lệ | (True, 2) | (True, 2) | PASS |
| N tách tệp chờ bị lỗi | (False, True, (2, 0)) | (False, True, (2, 0)) | PASS |
| N giữ ngày hợp lệ khi một ngày lỗi | True | True | PASS |
| N lưu bản gốc khi thống kê bị lỗi | True | True | PASS |
| N chưa ghi được tệp chờ thì không đổi lịch sử | (True, 0, False) | (True, 0, False) | PASS |
| N nghỉ ngay lúc tạm dừng hoãn | (False, False, 0, 30) | (False, False, 0, 30) | PASS |
| N tắt đặt lại, bỏ qua thao tác tạm dừng trong lúc khóa | (False, 0, 30) | (False, 0, 30) | PASS |
| N không mất nghỉ tạm dừng qua ngày | (True, 5, 15) | (True, 5, 15) | PASS |
| N đủ hai nửa sau khi tiếp tục qua ngày | (True, 3, 600) | (True, 3, 600) | PASS |
| N thử không làm hết nghỉ giữa phiên khi thoát | (5, 15) | (5, 15) | PASS |
| N không suy diễn tỷ lệ từ tệp chưa ghi hoàn tất | — | — | PASS |
| N không thêm trường completed cho ngày chưa theo dõi | False | False | PASS |
| S giữ dòng hợp lệ đầu tiên, xếp theo giờ kết thúc | 1-3,5-9 | 1-3,5-9 | PASS |
| S chỉ sửa sau khi sao lưu | (True, 2) | (True, 2) | PASS |
| S giữ các dòng sau dòng thiếu mốc hoặc sai kiểu | 1,7 | 1,7 | PASS |
| S không nhập nửa đầu tệp bị cắt | (1, 6) | (1, 6) | PASS |
| S đọc dữ liệu cũ UTF-16 và đoạn đủ 24 giờ | (1, True) | (1, True) | PASS |
| S không lặp khi đồng hồ bị chỉnh lùi | 5000,1,90000000 | 5000,1,90000000 | PASS |
| S tách đúng đoạn vắt qua ranh giới 12 tháng | (9000, 2, 5000) | (9000, 2, 5000) | PASS |
| S báo cáo chi tiết vẫn có dòng sang ngày và ngày cũ | (True, True) | (True, True) | PASS |
| S chia sẻ chuỗi lý do thông dụng | True | True | PASS |
| S khay lúc bắt đầu | 1/6  ·  10:00  ·  Nghỉ giữa phiên · 20 giây | 1/6  ·  10:00  ·  Nghỉ giữa phiên · 20 giây | PASS |
| S dùng lại giây và nhãn trong cùng lượt vẽ | (True, True) | (True, True) | PASS |
| S khay lúc tiếp tục | 1/6  ·  10:00   ·   Nghỉ ngắn 30 giây | 1/6  ·  10:00   ·   Nghỉ ngắn 30 giây | PASS |
| S thay nhãn khi sang phiên | (2/6, 10:00) | (2/6, 10:00) | PASS |
| S khay khi tạm dừng | 2/6  ·  Ⅱ 10:00 · Đã tạm dừng | 2/6  ·  Ⅱ 10:00 · Đã tạm dừng | PASS |
| H bình thường | Dur { work = 20, far = 30, closed = 0, medium = 60, mediumMin = 5, longer = 120, longMin = 15, notice = 10, midpoint = 0, Profile = Bình thường, Summary = Ngắn 30 giây · Vừa 5 phút · Dài 15 phút, Describe = Bình thường · Giữa phiên 0 giây · Mỗi 20 phút nghỉ 30 giây · Mỗi 60 phút nghỉ 5 phút · Mỗi 120 phút nghỉ 15 phút · Báo trước 10 giây } | Dur { work = 20, far = 30, closed = 0, medium = 60, mediumMin = 5, longer = 120, longMin = 15, notice = 10, midpoint = 0, Profile = Bình thường, Summary = Ngắn 30 giây · Vừa 5 phút · Dài 15 phút, Describe = Bình thường · Giữa phiên 0 giây · Mỗi 20 phút nghỉ 30 giây · Mỗi 60 phút nghỉ 5 phút · Mỗi 120 phút nghỉ 15 phút · Báo trước 10 giây } | PASS |
| H báo mốc 20 | (-1, 10) | (-1, 10) | PASS |
| H độ dài 20 | 30 | 30 | PASS |
| H nghỉ mốc 20 | (0, 30) | (0, 30) | PASS |
| H tiếp tục mốc 20 | (3, 1200) | (3, 1200) | PASS |
| H báo mốc 40 | (-1, 10) | (-1, 10) | PASS |
| H độ dài 40 | 30 | 30 | PASS |
| H nghỉ mốc 40 | (0, 30) | (0, 30) | PASS |
| H tiếp tục mốc 40 | (3, 1200) | (3, 1200) | PASS |
| H báo mốc 60 | (-1, 10) | (-1, 10) | PASS |
| H độ dài 60 | 300 | 300 | PASS |
| H hoãn vừa | (-1, 10) | (-1, 10) | PASS |
| H giữ nghỉ vừa | 300 | 300 | PASS |
| H nghỉ mốc 60 | (0, 300) | (0, 300) | PASS |
| H tiếp tục mốc 60 | (3, 1200) | (3, 1200) | PASS |
| H báo mốc 80 | (-1, 10) | (-1, 10) | PASS |
| H độ dài 80 | 30 | 30 | PASS |
| H nghỉ mốc 80 | (0, 30) | (0, 30) | PASS |
| H tiếp tục mốc 80 | (3, 1200) | (3, 1200) | PASS |
| H báo mốc 100 | (-1, 10) | (-1, 10) | PASS |
| H độ dài 100 | 30 | 30 | PASS |
| H nghỉ mốc 100 | (0, 30) | (0, 30) | PASS |
| H tiếp tục mốc 100 | (3, 1200) | (3, 1200) | PASS |
| H báo mốc 120 | (-1, 10) | (-1, 10) | PASS |
| H độ dài 120 | 900 | 900 | PASS |
| H nghỉ mốc 120 | (0, 900) | (0, 900) | PASS |
| H tiếp tục mốc 120 | (3, 1200) | (3, 1200) | PASS |
| H tính giờ hoãn, không thêm phiên | (7500000, 6, 7) | (7500000, 6, 7) | PASS |
| H trưa | (0, 1500) | (0, 1500) | PASS |
| H hết nghỉ trưa | (3, 1200) | (3, 1200) | PASS |
| H chờ | (4, 0) | (4, 0) | PASS |
| H nhớ lịch vừa khi mở lại | (0, 300) | (0, 300) | PASS |
| H cấu hình tùy chỉnh | Dur { work = 10, far = 22, closed = 8, medium = 30, mediumMin = 4, longer = 60, longMin = 12, notice = 7, midpoint = 0, Profile = Tùy chỉnh, Summary = Ngắn 30 giây · Vừa 4 phút · Dài 12 phút, Describe = Tùy chỉnh · Giữa phiên 0 giây · Mỗi 10 phút nghỉ 30 giây · Mỗi 30 phút nghỉ 4 phút · Mỗi 60 phút nghỉ 12 phút · Báo trước 7 giây } | Dur { work = 10, far = 22, closed = 8, medium = 30, mediumMin = 4, longer = 60, longMin = 12, notice = 7, midpoint = 0, Profile = Tùy chỉnh, Summary = Ngắn 30 giây · Vừa 4 phút · Dài 12 phút, Describe = Tùy chỉnh · Giữa phiên 0 giây · Mỗi 10 phút nghỉ 30 giây · Mỗi 30 phút nghỉ 4 phút · Mỗi 60 phút nghỉ 12 phút · Báo trước 7 giây } | PASS |
| H báo tùy chỉnh | (-1, 7) | (-1, 7) | PASS |
| H nhắm mắt nằm trong tổng | (1, 8) | (1, 8) | PASS |
| H kết thúc đúng tổng | (3, 600) | (3, 600) | PASS |
| H cấm thu gọn phiên làm việc | False | False | PASS |
| H thu gọn vẫn đếm | (True, 1497) | (True, 1497) | PASS |
| H mở lại giữ thời gian | (False, 1497) | (False, 1497) | PASS |
| H tiếp tục sau nâng cấp | (3, 412) | (3, 412) | PASS |
| H chỉ phục hồi một lần | False | False | PASS |
| I mặc định | (Auto, True, True) | (Auto, True, True) | PASS |
| I pha màu lúc 0 giờ | 1 | 1 | PASS |
| I pha màu lúc 6 giờ | 1 | 1 | PASS |
| I pha màu lúc 7 giờ | 0,5 | 0,5 | PASS |
| I pha màu lúc 8 giờ | 0 | 0 | PASS |
| I pha màu lúc 12 giờ | 0 | 0 | PASS |
| I pha màu lúc 17 giờ | 0 | 0 | PASS |
| I pha màu lúc 18 giờ | 0,5 | 0,5 | PASS |
| I pha màu lúc 19 giờ | 1 | 1 | PASS |
| I pha màu lúc 23 giờ | 1 | 1 | PASS |
| I cố định ngày | 0 | 0 | PASS |
| I cố định đêm | 1 | 1 | PASS |
| I trước nửa phiên | False | False | PASS |
| I nhắc giữa phiên | Chớp mắt nhẹ | Chớp mắt nhẹ | PASS |
| I ẩn nhãn | False | False | PASS |
| I không nhắc khi dừng | False | False | PASS |
| I nhắc kết thúc | False | False | PASS |
| I lưu thiết lập | True | True | PASS |
| I không đổi bộ đếm | 593 | 593 | PASS |
| I không chốt phiên | (607000, 1) | (607000, 1) | PASS |
| I nhớ thiết lập | Comfort { Theme = Night, Quiet = False, Blink = False, Sound = True, StartTone = False, Tone = Mist, Level = 60, Adaptive = True } | Comfort { Theme = Night, Quiet = False, Blink = False, Sound = True, StartTone = False, Tone = Mist, Level = 60, Adaptive = True } | PASS |
| I đã tắt nhắc | False | False | PASS |
| I bắt đầu nghỉ không lặp | (0, 30) | (0, 30) | PASS |
| I kết thúc dù ẩn đồng hồ | (3, 1200) | (3, 1200) | PASS |
| I thu gọn chờ | (True, 4) | (True, 4) | PASS |
| I tiếp tục từ khay | (3, 1200) | (3, 1200) | PASS |
| J yên lặng trước khi nghỉ xong | 0 | 0 | PASS |
| J chuông một lần khi thu gọn và chờ | Finish | Finish | PASS |
| J không lặp sau Enter | 1 | 1 | PASS |
| J chuông tự động | 1 | 1 | PASS |
| J không báo lúc pause | Start | Start | PASS |
| J gộp 2 giai đoạn thành 1 âm kết thúc | Start,Finish | Start,Finish | PASS |
| J tắt âm báo | 0 | 0 | PASS |
| J không phát khi gập | 0 | 0 | PASS |
| J mở dội rồi đóng | False | False | PASS |
| J máy thức nền chưa có màn hình | False | False | PASS |
| J vẫn khóa | False | False | PASS |
| J xác nhận mở sau mở khóa | (-3, 5) | (-3, 5) | PASS |
| J không nhắc lặp khi resume-user | (-3, 4) | (-3, 4) | PASS |
| J không coi sáng là mở nắp | (-2, 0) | (-2, 0) | PASS |
| J màn tích hợp sau 12 giây | (-3, 5) | (-3, 5) | PASS |
| J tín hiệu đóng mới chặn dự phòng | (-2, 0) | (-2, 0) | PASS |
| J một sự kiện mở ổn định | (-3, 5) | (-3, 5) | PASS |
| J thiếu sự kiện sleep | (-2, 0) | (-2, 0) | PASS |
| J xác nhận thức thật | (-3, 5) | (-3, 5) | PASS |
| J chuyển nghỉ dài qua cài đặt | (0, 318) | (0, 318) | PASS |
| J giữ chuông sau chuyển phiên | 1 | 1 | PASS |
| J nâng cấp thiết lập cũ | (True, 60) | (True, 60) | PASS |
| J mức âm lượng sai | False | False | PASS |
| J màu khi thiếu kết quả | 0 | 0 | PASS |
| J dịu thêm khi độ sáng thấp | True | True | PASS |
| J màu đêm không sáng hơn | 1 | 1 | PASS |
| J tắt thích ứng | 0 | 0 | PASS |
| J WAV Mist | 145530 | 145530 | PASS |
| J âm lượng Mist | True | True | PASS |
| J WAV Wood | 88200 | 88200 | PASS |
| J âm lượng Wood | True | True | PASS |
| J WAV Bell | 219618 | 219618 | PASS |
| J âm lượng Bell | True | True | PASS |

522 PASS, 0 FAIL.
