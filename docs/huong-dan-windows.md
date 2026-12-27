# tVKey cho Windows – hướng dẫn nhanh

Windows 10 / 11 64-bit.

## Mở lên là dùng
1. Giải nén cả thư mục, để `tVKey.exe` và `tvkey.dll` cạnh nhau.
2. Thoát UniKey, EVKey hoặc bộ gõ khác đang chạy.
3. Mở `tVKey.exe`. Biểu tượng ở khay: **V** đỏ là đang gõ tiếng Việt, **E** là đang tắt.

Bản này chưa ký số nên Windows SmartScreen có thể cảnh báo khi mở lần đầu.

## Phím tắt
| Phím | Việc |
|---|---|
| `Ctrl + Shift` | Bật / tắt tiếng Việt (đổi được sang `Alt + Z`) |
| `Ctrl + Alt + Z` | Cứu chữ: sửa dòng vừa gõ khi quên bật, hoặc vùng đang bôi đen |
| `Tab` | Chèn gợi ý đang hiện (số tiền thành chữ, ngày âm lịch, địa chỉ mới, chính tả); `Esc` để ẩn. Trong Excel, `Tab` vẫn sang ô bên, bấm chuột để chèn (đổi được ở thẻ *Bộ gõ*) |

Bấm biểu tượng ở khay cũng bật / tắt; chuột phải để chọn kiểu gõ, chuyển bảng mã, đổi địa chỉ, mở cài đặt, thoát.

## Làm sạch dữ liệu
Mở thẻ *Làm sạch*, dán một cột từ Excel, chọn loại (văn bản, họ tên, điện thoại, ngày, số tiền, mã số thuế / CCCD), bấm *Sao chép* rồi dán lại. Dòng cần xem lại có ghi chú. Dữ liệu không rời khỏi máy.

## Đổi địa chỉ cũ sang mới
- **Khi đang gõ:** gõ xong `P. Bến Nghé, Q.1` thì địa chỉ mới hiện ra, nhấn `Tab` để thay.
- **Cả danh sách:** mở thẻ *Địa chỉ*, dán cột từ Excel, bấm *Sao chép* rồi dán lại. Dòng cần xem lại có ghi chú ở cột bên cạnh.

## Cần biết
- Không gõ được vào cửa sổ chạy quyền quản trị, trừ khi tVKey cũng chạy quyền đó.
- Ô mật khẩu chuẩn của Windows: phím đi thẳng. Ô mật khẩu trong trình duyệt không nhận ra được, hãy tắt tiếng Việt khi gõ.
- Cứu chữ ở vùng bôi đen dùng clipboard rồi trả lại phần chữ cũ; định dạng (đậm, màu…) của clipboard cũ không giữ được.
- Cài đặt nằm ở `tvkey.json` cạnh chương trình; chỗ đó không ghi được thì ở `%APPDATA%\tinsoftware\tVKey`.
- Gỡ: thoát tVKey, tắt *Khởi động cùng Windows* nếu đã bật, rồi xoá thư mục.
