# Nghỉ Mắt 1.3 · mã 6.3.0

## Vị trí thông báo

- Kiểm tra cửa sổ lớn mặc định, thanh gọn ở bốn góc và lời chào 3 giây. Đổi vị trí khi đang nghỉ phải giữ nguyên thời gian.
- Thử khi khóa rồi gập máy, đang tạm dừng và đang chờ bắt đầu thủ công. Không lặp lời chào hay trừ thời gian phiên mới.
- Kiểm tra vị trí trên màn hình phụ, chữ ở chế độ tương phản cao và nút thu gọn.

## Bộ nhớ khi dùng lâu

- Lấy mẫu khi chạy nền, trong lượt nghỉ giữa phiên, qua 10 lượt mở và đóng cửa sổ, rồi mở Âm báo và Lịch sử với dữ liệu 180 ngày.
- Kiểm tra riêng hoạt động của đồng hồ, màn hình khóa, cảm biến nắp máy và bản sao phục hồi khi dữ liệu hai kho lệch nhau.

## Đồng hồ và bộ nhớ

- Bỏ vạch chia và núm ở đầu vòng, bổ sung kiểu chỉ hiện số. Giữ thanh tiến độ theo phiên và lịch Đang phục hồi. Thử với nền ngày, đêm, trơn và cửa sổ hẹp.
- Tải ảnh vừa khung, tháo giao diện đã đóng, giảm dữ liệu trùng trong lịch sử. Xem lại chuông và thời gian cuối phiên sau nghỉ giữa phiên.
- Đo bộ nhớ vật lý cùng tác vụ và dữ liệu. Tách kết quả đo trực tiếp, thử nghiệm có kiểm soát và ước tính theo điểm ảnh. Đối chiếu với mục tiêu còn 5% mức cũ.

## Quy ước phát hành

Mỗi mục trong Shared/releases.json là một đợt phát hành. Giữ nguyên các mục đã phát hành và nối mục mới ở cuối. Mã cài đặt luôn tăng để hệ điều hành và bộ cập nhật nhận đúng thứ tự. Các số 0.1 đến 1.0 được quy đổi theo các mốc Mac đã xác minh. Xem [lịch sử](Lich-su.html).

- Chạy python3 phien_ban.py --next để xem nhãn kế tiếp. Chương trình dùng phép chia số nguyên, 0.9 sang 1.0 và 1.9 sang 2.0.
- Chạy python3 phien_ban.py --check để kiểm tra tính thống nhất của mã ứng dụng, bộ cài, tiêu đề và hướng dẫn.
- Chạy python3 -m unittest test_release để kiểm tra cách tính nhãn và lập danh mục.
- Chạy python3 Dong-goi.py --windows THU_MUC_PHAT_HANH để xác minh mã trên hai nền tảng, tạo lịch sử ngoại tuyến và đóng gói. Thư mục kết quả thử nghiệm vẫn đặt theo mã kỹ thuật.


## Giao diện và tương tác

1. Đối chiếu màn hình 5.0.2 với luồng làm việc, nghỉ, hoãn, khóa và trở lại. Tham khảo [thiết kế macOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos), [biểu đồ](https://developer.apple.com/design/human-interface-guidelines/charts), [kiểu chữ Windows](https://learn.microsoft.com/en-us/windows/apps/design/style/typography) và [chế độ tương phản](https://learn.microsoft.com/en-us/windows/apps/design/accessibility/high-contrast-themes).
2. Dùng giờ của ứng dụng cho vòng đếm, các nửa phiên và vạch chu kỳ. Thiết kế bảng nhỏ cho màn hình hẹp, giữ lối tắt và thao tác tạm dừng. Tách hướng dẫn và thời gian trên màn nghỉ. Giữ nguyên lịch và quy tắc khóa màn hình.
3. Cho phép xem trước từng phiên, thay đổi kích thước cài đặt và đối chiếu các chỉ số theo ngày hoặc tháng. Trên Windows, bổ sung tiến độ và lịch sử 7 ngày.
4. Dựng các trạng thái bằng dữ liệu mẫu. Kiểm tra lịch áp dụng, lần nghỉ sau 4/6, lựa chọn cũ và mốc 1/6. Thử cài đặt và quay lui trong thư mục riêng. Đối chiếu nội dung gói và xác minh lại dữ liệu trên máy sau nâng cấp.

## 5.0.2 · Khóa màn hình giữa lượt nghỉ

1. Phân biệt khóa được hệ điều hành xác nhận với gián đoạn hiển thị. Khi khóa, đặt lại chu kỳ kể cả khi lời nhắc đang hiện, không cộng lượt nghỉ đủ. Giữ tùy chọn cũ, lịch sử và hẹn giờ.
2. Phát lại tín hiệu ở bước đầu sau phiên 4/6 trên cả hai nền tảng. Kiểm tra màn hình sáng, tắt trước hoặc tắt sau, tín hiệu lặp và đóng mở ứng dụng.
3. Xác minh việc chuyển dữ liệu cũ trên bản sao và đóng gói. Kiểm tra phiên bản thực sự chạy sau khi cập nhật.

## Bản 5.0.1

## Kiểm tra bổ sung sau 5.0.0

1. Dùng mã 5.0.0 để tái hiện các lỗi khi khóa màn hình, chuyển ngày và khi không thể ghi trạng thái. Giữ lại kết quả để kiểm tra cùng kịch bản sau khi sửa.
2. Bảo vệ từng lượt hoãn, nghỉ và các đoạn công việc. Kiểm tra một lần gập chỉ đặt lại một lần, các mốc 4/6 và 1/6, lỗi nhập lịch sử và phục hồi khi tệp bị hỏng.
3. Thống nhất ngày dương lịch, mốc 00:00 và báo cáo CSV. Kiểm tra cài đặt bị gián đoạn trong thư mục tạm trước khi đóng gói.
4. Xác minh trên bản đã biên dịch và đối chiếu tệp trong gói. Kiểm tra riêng trên thiết bị thật khi có quyền.

## Lộ trình 5.0.0

Mục tiêu là giữ lịch Đang phục hồi làm mặc định cho người dùng mới, bảo toàn lịch đã chọn khi nâng cấp và dùng chung quy tắc đếm phiên trên Mac, Windows. Chỉ phát hành sau khi kiểm tra các thay đổi trên bản sao riêng.

| Thứ tự | Công việc | Nghiệm thu |
| --- | --- | --- |
| 1 · P1 | I01 M01–03 W01–02 | Không phục hồi từ bản sao hỏng. Giữ đúng lượt nghỉ, hoãn, tạm dừng và các đoạn chưa lưu. Khôi phục trạng thái khởi động nếu cài đặt thất bại. |
| 2 · P2 | M04–09 I02–04 W03–06 | Thử các thứ tự khóa, tắt màn hình và gập nắp, chuyển phiên khi cập nhật chậm, lịch sai, thử chuông, dừng dịch vụ và lỗi ghi. |
| 3 · P3 | M10–12 I05 W07 | Đồng bộ nhãn, phản hồi và tệp trạng thái. Đo thử lịch sử lớn. Tách bộ cài gọn và mã nguồn. Đối chiếu hướng dẫn với công cụ kiểm thử. |
| 4 · Đồng bộ | Ba lịch chung, số phiên và lịch sử | Chạy cùng dữ liệu Shared/rhythms.json. Kiểm tra một chu kỳ đầy đủ, lịch tùy chỉnh, giữ lịch sử khi gập máy và khôi phục dữ liệu. |
| 5 · Phát hành | Mac và Windows | Đối chiếu mã, gói phát hành, chữ ký cục bộ, kết quả kiểm thử và giới hạn trên máy thật. Kiểm tra bản đang chạy sau cập nhật. |

Những thay đổi theo lộ trình 4.2, 4.3, 4.4 và 5.0 được tích hợp trong cùng một lần phát hành để tránh phải cài bốn lần. Không đồng bộ dữ liệu cá nhân qua mạng.
