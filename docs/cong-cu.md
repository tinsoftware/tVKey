# Công cụ văn bản

Nằm ở `crates/tvkey-tools`, chạy không cần mạng. Kiểm thử: `crates/tvkey-tools/tests/tools.rs`.

## Chuyển bảng mã

| Bảng mã | Nguồn | Đích | Ghi chú |
|---|---|---|---|
| Unicode dựng sẵn, Unicode tổ hợp | có | có | |
| TCVN3 (ABC) | có | có | Phông .VnTime, .VnArial… |
| VNI Windows | có | có | Phông VNI-Times… |
| VIQR | có | có | Dấu câu sát nguyên âm được thêm `\` khi xuất |
| UTF-8 lỗi hiển thị (`Tiáº¿ng`) | có | – | |
| Không dấu | – | có | |

- **Tự nhận biết:** giải mã thử từng kiểu, chọn kiểu ra nhiều âm tiết tiếng Việt có dấu nhất. Văn bản quá ngắn có thể đoán sai; chọn tay được.
- **TCVN3 không có mã cho chữ hoa kèm dấu thanh** (Ế, Ộ…). Khi xuất, lõi dùng mã chữ thường (hiện hoa nhờ phông .VnTimeH). Khi đọc, lõi
  đoán chữ hoa theo các chữ bên cạnh; chữ hoa có dấu ở đầu câu ("Ấn Độ") có thể thành chữ thường.
- Chỉ chuyển chữ thuần. Tệp Word giữ định dạng chưa hỗ trợ.

Đã đối chiếu bảng TCVN3 với `iconv` (khớp toàn bộ) và VNI với một thư viện độc lập.

## Cứu chữ

`tieengs vieetj` → tiếng việt, theo kiểu gõ đang chọn. Bỏ qua cụm đã có dấu, email, địa chỉ web, đường dẫn. Từ tiếng Anh trùng cách gõ một âm
tiết đúng vẫn bị đổi, nên luôn phải do người dùng bấm.

## Gợi ý "gõ ra kết quả"

| Gõ | Ra |
|---|---|
| `1250000`, `1.250.000đ`, `1tr25`, `1,25 triệu` | 1.250.000 đồng (Một triệu hai trăm năm mươi nghìn đồng) |
| `rằm tháng giêng 2027`, `15/1/2027 âm` | Thứ Bảy, 20/02/2027 |
| `mùng 10 tháng 3`, `23 tháng chạp`, `giao thừa` (thiếu năm: lần gần nhất sắp tới) | ngày dương |
| `âm 20/2/2027`, `hôm nay âm` | rằm tháng Giêng năm Đinh Mùi |

Quy tắc cho vỏ: chỉ gợi ý, không tự chèn; chỉ giữ phím Tab khi đang có gợi ý; Esc để ẩn; tắt được; không bao giờ chạy trong ô mật khẩu.
Không gợi ý cho số trần dưới 100.000, số bắt đầu bằng 0 (điện thoại), "23 tháng 3" (ngày dương).

## Âm lịch

Tính theo thiên văn ở múi giờ +7, từ 1968 tới 2100, nên Tết 1985, 2007, 2030 khác lịch Trung Quốc như thực tế. Đối chiếu với một thuật toán khác
cho 1968–2099: khớp 1.629 / 1.631 tháng; hai tháng lệch một ngày ở thập niên 2070 vì trăng non rơi sát nửa đêm.
