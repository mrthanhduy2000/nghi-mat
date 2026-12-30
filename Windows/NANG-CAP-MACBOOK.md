> Tài liệu lịch sử cho phiên bản 3.1. Các tham chiếu đến phụ lục và gói cũ chỉ áp dụng cho lần bàn giao trước. Xem PARITY.md và README.md để biết cách dùng và kiểm tra 6.2.0.

# Nghỉ Mắt cho MacBook · Đặc tả nâng cấp lên mức tính năng Windows 3.1

Gửi đội macOS. Hãy nâng cấp ứng dụng Mac đang có, giữ dữ liệu người dùng và trải nghiệm menu bar gốc. Mốc so sánh là mã Mac trong ref.txt của phụ lục. Nếu bản Mac đang phát hành đã khác, hãy đối chiếu trước khi di chuyển dữ liệu. Gói này chứa đặc tả và mã tham khảo Windows, chưa có bản macOS mới.

## 1. Những gì thay đổi qua từng bản

| Phạm vi | Mac ban đầu | Đích nâng cấp |
|---|---|---|
| Lịch | 20 phút làm việc, 20 giây nhìn xa rồi 20 giây nhắm mắt | 3 mức nghỉ theo phút tích lũy, nghỉ trưa riêng, vẫn đọc được cấu hình hai bước |
| Báo trước | 3 giây trước nghỉ, 5 giây khi mở máy | 10 giây trước nghỉ có thể chỉnh, giữ báo mở máy riêng |
| Cài đặt | 3 trường thời lượng | 8 trường, 2 mẫu điền nhanh, 5 trang tùy chọn |
| Tương tác | Menu thanh trạng thái, cửa sổ nhắc, chờ và báo thức máy | Thêm bảng nhanh, thu gọn, hiện lại, ẩn đồng hồ, báo hoàn thành |
| Hình ảnh | Bảng màu và thanh tiến độ theo pha | Cảnh hồ sáng và tối, phối màu theo giờ và độ sáng, nền trơn, ưu tiên tương phản |
| Âm thanh | Chưa có hệ thống chuông tùy chỉnh | 3 giai điệu, nghe thử, âm lượng riêng, âm bắt đầu tùy chọn |
| Chăm sóc mắt | Chỉ dẫn theo pha | Nhắc chớp mắt giữa phiên, nội dung ngoại tuyến có nguồn |
| Nắp máy | Đã có pollLid, ioreg, màn hình tích hợp, ngủ và khóa phiên | Xác minh mở ổn định, xử lý thức nền, thử lại có giới hạn và trang trạng thái trực tiếp |
| Chạy nền | Đã có LaunchAgent, cài đặt và chốt dữ liệu | Giữ một bộ đếm, tự chạy khi đăng nhập, kiểm tra sẵn sàng, phục hồi lỗi và nâng cấp an toàn |
| Lịch sử | Đã có nhật ký, tổng ngày, CSV, checkpoint | Tách tiến độ lịch nghỉ khỏi báo cáo thời gian, chuyển phiên khi cập nhật |

Windows v1 chuyển nền tảng và kiểm tra hành vi cũ. V2 thêm lịch ba mức, thu gọn, nghỉ trưa và lưu tiến độ. V3 thiết kế lại cửa sổ, bảng nhanh, chủ đề và chăm sóc mắt. V3.1 thêm âm thanh, màu theo màn hình, kiểm tra cảm biến và cải thiện khởi động. Xem PARITY-v1.md để tra từng nhóm hàm Mac theo dòng, PARITY-v2.md, PARITY-v3.md và PARITY.md để xem bằng chứng theo bản.

## 2. Lịch và thuật toán

| Trường lưu | Mặc định | Giới hạn trên giao diện |
|---|---:|---|
| work | 20 | 1–120 phút |
| far + closed | 30 | Tổng nghỉ ngắn 1–600 giây |
| medium | 60 | 1–720 phút |
| mediumMin | 5 | 1–60 phút |
| longer | 120 | 1–960 phút |
| longMin | 15 | 1–90 phút |
| notice | 10 | 1–60 giây |
| closed | 0 | 0–300 giây, nhỏ hơn tổng nghỉ ngắn |

- Lưu far bằng tổng nghỉ ngắn trừ closed. Ví dụ nhập 30 và 10 sẽ nhìn xa 20 giây rồi nhắm mắt 10 giây. Không cộng thêm 10 giây ở cuối. Nếu closed bằng 0 thì bỏ hẳn pha nhắm mắt.
- Chỉ nhận số nguyên 1–3 chữ số sau khi bỏ khoảng trắng ngoài. Chu kỳ ngắn < vừa < dài. Cả vừa và dài đều chia hết cho ngắn. Thời lượng nghỉ khi quy cùng đơn vị cũng tăng dần. Báo lỗi cạnh ô, chọn nội dung sai, giữ nguyên lịch khi ghi thất bại.
- Mặc định điền 20/30/60/5/120/15/10/0 theo thứ tự bảng. Mẫu 20–20–20 chỉ đổi tổng nghỉ ngắn thành 20 giây và nhắc nhìn xa khoảng 6 m. Cả hai mẫu chỉ điền ô. Lưu và bắt đầu lại mới áp dụng, đặt lại tiến độ và bắt đầu lịch mới. Hủy giữ nguyên phiên.
- Mỗi phiên làm việc bình thường hoàn tất cộng work phút vào tiến độ trong ngày địa phương. Kiểm tra chia hết cho longer trước, tiếp đến medium, cuối cùng nghỉ ngắn. Chỉ hiện một lần nghỉ. Không dùng số lần mở app hay thời gian trôi qua kể từ đầu ngày.
- Mặc định tại phút 20/40/60/80/100/120/140, thời lượng lần lượt 30/30/300/30/30/900/30 giây. Khi tùy chỉnh, tiếp tục kiểm tra bội số thay vì ép xóa bộ đếm tại mốc dài. Ngày mới khởi tạo lại tiến độ. Mở lại cùng ngày giữ tiến độ.
- Nghỉ ngay, lượt thử, thời gian nghỉ, hoãn và các đoạn làm việc chưa trọn không được cộng thành phiên đủ. Báo cáo thời gian vẫn tính phần thực sự làm việc. Hoãn 5 phút ở cửa sổ báo trước phải giữ loại nghỉ đang đến hạn. Nghỉ trưa 25 phút do người dùng chọn trong menu, không tự kích hoạt vào giờ cố định.

## 3. Luồng cửa sổ và thao tác

1. Chờ màn hình khả dụng → báo mở máy 5 giây nếu bật → làm việc → báo trước → nhìn xa hoặc nghỉ vừa, dài, trưa → nhắm mắt nếu có → tự làm việc hoặc chờ thủ công. Tạm dừng là cờ riêng. Mã pha tương ứng trong Engine.cs là −2, −3, 3, −1, 0, 1, 4. Không cần thêm pha 2.
2. Báo mở máy nhỏ, không giành tiêu điểm, không cản chuột. Hiện thời lượng phiên và lượt nghỉ kế tiếp. Không lặp khi Windows hoặc macOS gửi nhiều sự kiện thức.
3. Báo trước có đếm ngược, Nghỉ ngay và Hoãn 5 phút. Esc khi cửa sổ này có tiêu điểm là hoãn. Hết hạn tự nghỉ.
4. Khi nghỉ, mặc định ẩn số để người dùng rời mắt. Hiện đồng hồ chỉ thay đổi tạm thời. Dấu trừ hoặc Esc thu gọn, đồng hồ và âm báo vẫn hoạt động. Menu có Hiện cửa sổ nghỉ. Nếu có hai bước thì chỉ phát chuông kết thúc sau bước cuối.
5. Nghỉ ngắn hướng dẫn nhìn vật thật cách khoảng 6 m và chớp mắt nhẹ. Nghỉ vừa gợi ý đứng lên, đi lại. Nghỉ dài gợi ý rời màn hình. Nghỉ trưa cho phép nghỉ ngơi hoặc chợp mắt.
6. Hoàn thành hiện dấu kiểm trong 6 giây trên nhãn nếu nhãn bật. Chế độ tự động bắt đầu làm việc ngay. Thủ công hiện lại cửa sổ “Nghỉ xong rồi”, chờ Bắt đầu phiên mới hoặc Enter. Giữ lựa chọn qua lần mở lại. Tự chạy lúc đăng nhập và tự bắt đầu sau nghỉ là hai lựa chọn độc lập.
7. Tạm dừng giữ thời gian còn lại trong tiến trình. Khi mở lại chỉ phục hồi số dư phiên làm việc thật. Không biến thời gian thử hoặc hoãn thành thời lượng phiên mới. Gập nắp hoặc ngủ thật khi đang tạm dừng giữ cờ dừng và đưa số dư về đủ một phiên.

## 4. Thiết kế và điều khiển

- Trên Mac đề xuất nhấp biểu tượng mắt mở popover, có lối vào menu đầy đủ bằng chuột và bàn phím. Bảng nhanh gồm trạng thái, giờ còn lại, loại và độ dài nghỉ sắp tới, thanh tiến độ, Nghỉ ngay, Tạm dừng/Tiếp tục, tổng hôm nay, số phiên đủ, chế độ phiên tiếp theo, nút chuông, lịch, hiển thị, chăm mắt và lịch sử. Xem Results/Quick.png.
- Giữ menu lịch sử, xuất CSV, hoãn, đếm lại, chọn tự động/thủ công, báo mở máy và chẩn đoán. Thêm nghỉ trưa, ẩn/hiện nhãn, bật/tắt chuông, mở từng trang và thoát. Trên Mac có thể dùng chữ cạnh biểu tượng thay nhãn nổi Windows.
- Năm trang theo thứ tự Lịch nghỉ, Hiển thị, Chăm sóc mắt, Âm báo, Thích ứng. Tùy chọn ngoài lịch lưu ngay, không khởi động lại phiên. Hỗ trợ Tab, chuyển trang bằng bàn phím, Enter lưu trong ô số, Esc đóng bỏ phần lịch chưa lưu. Dùng tên điều khiển rõ cho VoiceOver và chỉ báo chọn ngoài màu sắc.
- Hình tham chiếu trong Results gồm Settings, Appearance, Care, Sound, Smart, Welcome, Notice, Night, NightClock, Plain, Phase4 và Wait ở bốn tỷ lệ. Đây là dữ liệu thử. Bố cục tham chiếu 920 × 600 cho nghỉ, 880 × 624 cho cài đặt, 392 × 464 cho bảng nhanh. Co theo vùng dùng được, tránh Dock và menu bar, đặt lại sau thay đổi màn hình. Không ép kích thước pixel Windows lên Retina.
- Dùng Dawn.png và Dusk.png trong src, chữ sáng trên lớp phủ xanh đậm, nhấn bạc hà cho hành động chính, vàng ấm cho báo trước. Tiêu đề serif, nội dung sans dễ đọc. Giữ nút chính ổn định, không nhấp nháy. Ưu tiên nền trơn khi bật tương phản cao.
- Bốn chế độ Tự động, Ban ngày, Ban đêm, Nền trơn. Tỷ lệ cảnh đêm t = 1 trước 06h, giảm tuyến tính về 0 lúc 08h, giữ đến 17h, tăng tuyến tính lên 1 lúc 19h. Chế độ cố định không pha theo cảm biến.
- Nếu Tự động và bật Màu theo màn hình, với độ sáng B từ 0 đến 100 dùng t + (1 − t) × 0,72 × clamp((55 − B)/55, 0, 1). Chỉ làm dịu thêm. Mốc 55% là quyết định thiết kế. Windows lấy mẫu khoảng 5 giây khi có cảnh hiển thị và đọc được mức sáng, 90 giây khi chạy nền. Trên Mac nếu không có nguồn phù hợp dùng giờ địa phương và ghi rõ. Không dùng API riêng, không thay độ sáng hệ thống, không suy ra ánh sáng phòng.

## 5. Âm báo để người dùng nhìn ra ngoài

| Tệp trong Results | Tên | Nốt theo Hz | Khoảng cách giữa nốt |
|---|---|---|---|
| Mist.wav | Sương mai | 523,25 → 783,99 | 340 ms |
| Wood.wav | Mộc | 523,25 → 659,25 | 240 ms |
| Bell.wav | Ngân dài | 392 → 493,88 → 587,33 | 370 ms |

Mặc định cài mới bật chuông cuối, Sương mai 60%, tắt âm bắt đầu. Cấu hình cá nhân đang chọn Ngân dài 60%, thủ công sau nghỉ. Không ghi đè tùy chọn đã có. Âm bắt đầu tùy chọn là một nốt 440 Hz. Âm lượng riêng 10–100% theo bước 10%, có nút nghe thử. Các WAV mẫu đã kết xuất ở 60%, tránh giảm thêm 60% lần nữa. Muốn có toàn dải, kết xuất từ Chime.Render ở 100% rồi áp dụng mức âm một lần.

Phát cục bộ ngoài luồng giao diện, một lần mỗi lượt hoàn tất, cả khi thu gọn. Không phát nếu dừng, hủy, khóa, ngủ, gập nắp hoặc chuyển giữa hai bước nghỉ. Dừng âm đang phát khi tắt chuông hoặc mất phiên hoạt động. Không tự bật tiếng hệ thống. Khi lỗi đầu ra, bộ đếm vẫn chạy và có phản hồi bằng chữ. Phân biệt API phát thành công với người dùng thực sự nghe được.

## 6. Nhận diện máy và tình huống khó

- Tách trạng thái nắp mở/đóng/chưa rõ, ngủ, chờ xác nhận màn hình, màn hình tắt, khóa và rời phiên. Không dùng chuột, bàn phím hay camera để suy đoán. Gập hoặc ngủ thật chốt đoạn, xóa chờ thủ công cũ và ngừng âm. Mất màn hình tạm thời chỉ ẩn trạng thái chờ thủ công. Không cộng thời gian máy ngủ.
- Khi đã đóng, một tín hiệu mở ổn định ít nhất 200 ms là đủ nếu máy thức, màn hình hoạt động và phiên đã mở khóa. Tín hiệu đóng mới hủy xác minh. Bỏ tín hiệu mở trong khi ngủ. Không đòi hai thông báo mở liên tiếp.
- Thức nền chưa cho phép đếm. Đọc lại khi thức, mở khóa, màn hình sáng lại hoặc đổi trạng thái nắp. Windows hẹn kiểm tra lần đầu sau 250 ms rồi thêm 1,5 / 3 / 5,5 giây nếu cần, tối đa bốn lượt. Không lặp thông báo hoặc tạo thêm đồng hồ.
- Nếu thiếu sự kiện mở sau khi thức thật, chỉ dùng dự phòng sau ít nhất 12 giây, mẫu nắp cuối có trước lần thức, không có báo đóng mới, màn hình tích hợp hoạt động và phiên khả dụng. Khi đó đánh dấu nắp chưa rõ. Màn hình ngoài sáng riêng lẻ không chứng minh nắp mở. Trên Mac giữ kiểm soát thời gian chờ và hủy truy vấn ioreg cũ nếu vẫn dùng cơ chế gốc.
- Trang Thích ứng hiển thị chế độ màu, độ sáng nếu biết, nắp, màn hình và phiên, đăng nhập tự động, thời điểm nhận tín hiệu gần nhất. Kiểm tra lại phải có kết quả hoặc thông báo chưa nhận mẫu mới sau khoảng 12 giây. Thời điểm đọc lại có thể khác thời điểm người dùng mở nắp.
- Nhật ký vòng giữ 80 sự kiện, báo cáo hiển thị 20 gần nhất, trạng thái hiện tại, cấu hình và lỗi đọc ghi. Không đưa nội dung màn hình vào nhật ký.

## 7. Nâng cấp dữ liệu và vận hành

- Giữ thư mục dữ liệu Mac hiện có. Sao lưu trước chuyển đổi. Đọc cấu hình cũ theo từng trường. Bản cũ có work, far, closed và thiếu notice giữ báo 3 giây. Mặc định mới áp dụng cho cài mới hoặc khi người dùng chọn đặt lại. Bổ sung lựa chọn dùng lịch mới có xem trước để tránh âm thầm đổi cấu hình cũ.
- durations.json lưu lịch. rhythm.json lưu ngày địa phương và phút phiên đủ. comfort.json lưu giao diện, chuông, âm lượng và thích ứng. Duy trì chế độ phiên, cờ chờ, nhãn, báo mở máy, tạm dừng và lịch sử. Dùng tệp tạm cùng thư mục và thay thế an toàn. Giữ bản dữ liệu hỏng để phục hồi.
- Đồng hồ dùng thời gian đơn điệu, ngày báo cáo dùng giờ địa phương. Ghi checkpoint khoảng 15 giây, chốt trước thoát hoặc cập nhật. Giữ lịch sử chi tiết và CSV theo ngày UTF-8 BOM, CRLF. Không ghi trùng đoạn sau sự cố.
- Có thể chuyển một lần phiên đang chạy bằng upgrade-session.json gồm at theo mili giây Unix, remaining theo mili giây, phase và kind. Chỉ nhận dữ liệu dưới 60 giây, không ở tương lai và số dư hợp lệ. Pha 3 giữ số dư làm việc. Pha 0/1 trừ thời gian cập nhật khỏi số dư nghỉ. kind 0/1/2/3 là ngắn/vừa/dài/trưa. Ưu tiên trạng thái tạm dừng và chờ đã lưu. Xóa dữ liệu chuyển sau đọc.
- Đăng nhập tự chạy cho tài khoản hiện tại. Không tạo hai tác vụ khởi động khi nâng cấp LaunchAgent cũ. Thoát chỉ kết thúc lần chạy hiện tại. Dừng thường trú phải tắt cả lần đăng nhập tới. Bật lại khôi phục tự chạy. Gỡ giữ lịch sử. Windows thử phục hồi tối đa ba lần cách nhau 30 giây sau lỗi, không khởi động lại sau thoát chủ động.
- Cài vào vị trí ổn định, chỉ một bộ đếm mỗi tài khoản. Chốt bản cũ, thay bản mới, xác nhận sẵn sàng, phục hồi nếu lỗi. Giữ các thao tác tương đương install, settings, status, diagnose, log, test, loop-test, stop, start, uninstall. Không sao chép cơ chế .lnk, WMI, WTS hoặc WinMM sang macOS.

## 8. Chăm sóc mắt và quyền riêng tư

Nhắc chớp mắt bằng một dòng trên nhãn trong 7 giây giữa phiên thật từ 5 phút trở lên. Không mở thêm cửa sổ. Có thể tắt riêng. Trang Chăm sóc mắt có gợi ý nhìn xa, chớp mắt, bố trí màn hình, giảm phản chiếu và nghỉ dài. Dùng nội dung và liên kết trong README.md, đối chiếu Results/Care.png. Giải thích lịch là tùy chọn nhắc việc. Không hứa ngăn tái cận, không đưa ra phác đồ sau phẫu thuật. Không cần mạng để đếm, phát chuông, xem hướng dẫn hoặc lịch sử. Chỉ mở nguồn ngoài khi người dùng chọn.

## 9. Tiêu chí nghiệm thu MacBook

- [ ] Kiểm tra lịch đủ 140 phút giả lập, trùng mốc, qua nửa đêm, đổi lịch, nhập sai, tệp cũ và lỗi ghi.
- [ ] Kiểm tra nghỉ ngay, trưa, hoãn ở mốc 60 và 120, thu gọn, mở lại, tạm dừng, tự động và thủ công.
- [ ] Xác nhận đúng một chuông sau pha cuối bằng loa và tai nghe. Thử tắt tiếng, khóa, gập, ngủ, đổi đầu ra và nghe thử khi đang chạy.
- [ ] Gập mở thật, mở rồi gập ngay, thức nền, mở nắp còn khóa, mất mẫu mở, màn ngoài khi đóng nắp, cắm rút màn hình và thay đổi tỷ lệ hiển thị.
- [ ] Kiểm tra các mốc 06/08/17/19 giờ, độ sáng 10/55/100%, thiếu cảm biến, nền trơn, tương phản cao, bàn phím và VoiceOver.
- [ ] Đăng nhập lại thật, mở ứng dụng hai lần, nâng cấp giữa phiên, lỗi nâng cấp, lỗi tiến trình, thoát chủ động, tắt/bật tự chạy và gỡ giữ lịch sử.
- [ ] Trả bản Mac chạy được, nguồn, hướng dẫn, ảnh từng trạng thái, bảng kết quả đạt/chưa đạt và giới hạn phần cứng. Ghi rõ phiên bản macOS và dòng máy đã thử.

Tham chiếu Windows có 267 phép kiểm tra trong Results/Tests.md, 26 kiểm tra trong Results/Install.txt và một vòng thực trong Results/Smoke.txt. Các số này chỉ áp dụng cho Windows. Chưa kiểm chứng gập nắp vật lý và khởi động lại máy thật trong đợt Windows. Đội Mac cần kiểm chứng độc lập.
