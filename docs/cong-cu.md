# Công cụ văn bản

Nằm ở `crates/tvkey-tools`, chạy không cần mạng. Kiểm thử: `crates/tvkey-tools/tests/`.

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

## Làm sạch dữ liệu

Dán một cột từ Excel, mỗi dòng một ô. Dòng không chắc có ghi chú; dòng không đọc được giữ nguyên và ghi lý do.

| Loại | Việc làm |
|---|---|
| Văn bản | Unicode dựng sẵn, bỏ ký tự ẩn và khoảng trắng thừa, đổi chữ eth (Ð) giống hệt Đ, sửa dấu câu dính nhầm; tuỳ chọn sửa chính tả |
| Họ tên | Viết hoa đầu từ; tách họ, đệm, tên (biết Tôn Thất, Tôn Nữ, Âu Dương) |
| Điện thoại | Bỏ +84 và dấu ngăn, thêm số 0 Excel làm mất, đổi đầu số 11 số cũ, kiểm tra đầu số |
| Ngày | Về `dd/mm/yyyy`; nhận số ngày của Excel; ngày viết kiểu Mỹ thì ghi chú |
| Số tiền | Về số trần: `1tr25` → 1250000, `(500.000)` → -500000. Có ngoại tệ hoặc phần lẻ thì ghi chú |
| Mã số thuế, CCCD | Kiểm tra số kiểm tra (MST), mã tỉnh và độ dài (CCCD). Không tra cứu mã có tồn tại hay không |

- **Dòng trùng:** không phân biệt hoa thường, khoảng trắng, kiểu đặt dấu (hòa / hoà). Dòng gõ thiếu dấu chỉ được đánh dấu, không bao giờ tự bỏ.
- **Sắp xếp:** a ă â b c d đ…, thanh ngang huyền hỏi ngã sắc nặng; họ tên xếp theo tên trước.

## Chính tả

- Luật phụ âm đầu: nghành → ngành, gế → ghế. Đặt dấu sai chỗ: qúa → quá. hòa / hoà giữ như người viết.
- Hơn 200 cặp từ hay sai trong `crates/tvkey-tools/data/chinh-ta.txt` (tự soạn). Cặp phụ thuộc ngữ cảnh chỉ báo để xem lại.
- Khi đang gõ chỉ gợi ý lỗi chắc chắn, nhấn Tab mới sửa.
- **Không bắt được** từ đúng chính tả nhưng dùng sai nghĩa, trừ khi có trong danh sách.

Thử ngày 26/12/2026 trên khoảng 456.000 từ (UD Vietnamese, PhoNER, Tatoeba): báo 27 chỗ chính tả và 31 chỗ đặt dấu, đọc lại thì hầu hết là lỗi thật.

## Địa chỉ cũ → địa chỉ mới

Địa chỉ trước 01/07/2025 (xã, huyện, tỉnh) → hai cấp. Dùng khi đang gõ (gợi ý, nhấn Tab) hoặc cho cả danh sách.

- Đọc được `P. Bến Nghé, Q.1, TP.HCM`, `p ben nghe q1 hcm`, cột dán từ Excel, tên tỉnh hay viết tắt. Số nhà, tên đường giữ nguyên.
- **Phường, xã cũ bị chia:** khi gõ thì hiện các phương án; trong danh sách thì điền nơi nhận phần lớn và ghi chú các nơi còn lại.
- Thiếu phường xã, trùng tên quá nhiều, không nhận ra: giữ nguyên dòng và ghi lý do. Vốn đã là địa chỉ mới: giữ nguyên.
- Khi gõ chỉ gợi ý nếu tên khớp hẳn; tên sai dấu chỉ được đổi trong danh sách, kèm nhắc xem lại.
- Chưa có: mới → cũ, tra theo tên đường để biết phường bị chia thuộc bên nào.

Dữ liệu: `crates/tvkey-tools/data/NGUON.md`, cập nhật bằng `scripts/gen_address.py`. Kiểm thử đọc lại toàn bộ 10.926 tên cũ, có dấu và không dấu.
Đối chiếu ngày 26/12/2026 với nguồn độc lập vietnamadminunits: 10.068 mục có ở cả hai đều khớp tên. Hồ sơ pháp lý vẫn nên tra lại ở
https://danhmuchanhchinh.nso.gov.vn.

## Âm lịch

Tính theo thiên văn ở múi giờ +7, từ 1968 tới 2100, nên Tết 1985, 2007, 2030 khác lịch Trung Quốc như thực tế. Đối chiếu với một thuật toán khác
cho 1968–2099: khớp 1.629 / 1.631 tháng; hai tháng lệch một ngày ở thập niên 2070 vì trăng non rơi sát nửa đêm.
