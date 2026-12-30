# Nghỉ Mắt

Ứng dụng nhắc nghỉ mắt bằng tiếng Việt cho **macOS và Windows**. Nhìn lên thanh menu hoặc khay hệ thống để biết còn bao lâu đến lần nghỉ tiếp theo. Khi đến giờ, bạn có thể nghe chuông, nhìn ra xa và chờ âm báo kết thúc mà không cần theo dõi đồng hồ.

[**Tải bản ổn định 1.2 cho Mac**](https://github.com/mrthanhduy2000/nghi-mat/releases/download/v1.2/NghiMat-Mac-1.2.zip) · [**Tải 1.2 cho Windows**](https://github.com/mrthanhduy2000/nghi-mat/releases/download/v1.2/NghiMat-Windows-x64-1.2.zip) · [Điểm mới của bản 1.2](https://github.com/mrthanhduy2000/nghi-mat/releases/tag/v1.2)

<p align="center">
  <img src="docs/images/bang-nhanh.png" width="32%" alt="Bảng nhanh trên Mac đang ở nửa đầu phiên 3 trên 6, còn 9 phút 38 giây">
  <img src="docs/images/nghi-mat.png" width="64.4%" alt="Cửa sổ nghỉ ngắn với hướng dẫn chớp mắt nhẹ nhàng, đang ẩn đồng hồ">
</p>

## Thông báo trong mã nguồn 1.3

Trong **Cài đặt → Hiển thị**, chọn **Lớn ở giữa** để dùng cửa sổ lớn theo mặc định. Chọn một trong bốn góc để dùng thanh nhỏ. Lựa chọn áp dụng cho nghỉ giữa phiên, báo trước và nghỉ cuối phiên. Khi mở máy, lời chào hiện thời lượng làm việc trong **3 giây** trước khi phiên mới bắt đầu. Nếu đã tạm dừng, đồng hồ vẫn chờ bạn.

Mã nguồn 1.3 mang mã cài đặt **6.3.0**. Các liên kết tải ổn định ở trên vẫn trỏ tới 1.2. Xem [kiểm thử và gói dùng thử](https://github.com/mrthanhduy2000/nghi-mat/actions/workflows/desktop.yml) trên GitHub Actions.

## Bắt đầu

Tải gói ZIP dành cho hệ điều hành của bạn và giải nén toàn bộ thư mục. Giữ các tệp bên trong ở cùng vị trí.

| Nền tảng | Cách mở | Hướng dẫn |
| --- | --- | --- |
| macOS 13 trở lên · Apple Silicon | Trong Finder, mở `Cap-nhat-Nghi-Mat.command`. Sau khi cài xong, nhấp biểu tượng con mắt trên thanh menu. | [Dùng trên Mac](HUONG-DAN-MAC.md) |
| Windows 10 hoặc 11 · x64 | Mở `NghiMat.exe` để chạy ngay hoặc `Cai-dat.cmd` để cài và tự mở khi đăng nhập. Không cần cài thêm .NET. | [Dùng trên Windows](Windows/README.md) |

Bản Mac được ký cục bộ và chưa được Apple công chứng. macOS có thể chặn tệp tải về. Kiểm tra nguồn tải và [mã SHA-256](https://github.com/mrthanhduy2000/nghi-mat/releases/download/v1.2/SHA256SUMS.txt) trước khi mở. Gói **Source code** dành cho người muốn tự biên dịch.

## Một chu kỳ diễn ra thế nào?

Khi cài mới, ứng dụng chọn **Đang phục hồi**. Bạn làm việc 10 phút, nghỉ 20 giây, rồi làm tiếp 10 phút. Hai nửa này được tính là **một phiên**. Đồng hồ bắt đầu lại ở nửa sau nhưng số phiên vẫn giữ nguyên.

| Lịch | Làm việc mỗi phiên | Nghỉ giữa phiên | Tổng thời gian nghỉ sau 6 phiên |
| --- | ---: | ---: | ---: |
| Đang phục hồi | 2 × 10 phút | 20 giây | 24 phút |
| Bình thường | 20 phút | Không | 22 phút |
| Khô mắt nhiều | 2 × 7 phút 30 giây | 20 giây | 25 phút |

Sau phiên 3, bạn nghỉ **5 phút**. Sau phiên 6, bạn nghỉ **15 phút** rồi trở về phiên 1. Bốn lần nghỉ cuối phiên còn lại kéo dài 30 giây, riêng lịch Khô mắt nhiều là 45 giây. Tổng trong bảng đã bao gồm các lần nghỉ giữa phiên, chưa tính thời gian báo trước, hoãn hoặc chờ.

Bạn có thể đổi lịch, nghỉ ngay, tạm dừng hoặc chọn tự bắt đầu phiên mới. Trên Mac, mặc định khi khóa màn hình, ứng dụng trở về phiên đầu và giữ lịch sử. Nếu đang tạm dừng, đồng hồ vẫn chờ bạn bấm tiếp tục.

## Lịch sử nằm trên máy của bạn

Xem thời gian làm việc và các lần nghỉ theo ngày, xuất CSV để phân tích hoặc dùng JSON để chuyển lịch sử giữa hai máy. Việc chuyển dữ liệu do bạn chủ động thực hiện. Tệp xuất có thể chứa giờ làm việc cá nhân, nên hãy bỏ thông tin riêng tư trước khi gửi [báo lỗi](https://github.com/mrthanhduy2000/nghi-mat/issues).

Nghỉ Mắt là công cụ nhắc giờ. Tên các lịch chỉ giúp phân biệt cách chia thời gian. Nếu đang điều trị, hãy ưu tiên hướng dẫn của bác sĩ.

## Dành cho người phát triển

- **Mac** dùng Swift, AppKit và SwiftUI. Trên macOS có công cụ dòng lệnh Xcode, chạy `bash Mac/build.sh`. Dùng `bash Mac/test-install.sh` để thử quy trình cài đặt trong thư mục tạm.
- **Windows** dùng C# và WPF. Với .NET 10 SDK trên Windows, chạy `Build.cmd` trong thư mục `Windows`. Chạy lại kiểm thử bằng `Test.cmd`. Có thể kiểm tra riêng lõi xử lý bằng `dotnet run --project Windows/CheckCore` từ thư mục gốc.
- **Dùng chung** có [lịch mẫu](Shared/rhythms.json), [định dạng lịch sử](Shared/history-v1.json) và [các mốc phát hành](Shared/releases.json). Kiểm tra phiên bản bằng `python3 phien_ban.py --check` và chạy `python3 -m unittest test_release`.

Bản phát hành **1.2** tương ứng với mã cài đặt **6.2.0**. Xem [ghi chú phát hành](docs/releases/v1.2.md), [kết quả kiểm thử](Results/6.2.0/KET-QUA.md) và [phép đo bộ nhớ](Results/6.2.0/RAM.md).
