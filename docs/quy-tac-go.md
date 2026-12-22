# Quy tắc gõ

Hành vi chuẩn của lõi. Mỗi mục có ca kiểm thử tương ứng trong `crates/tvkey-core/tests/typing.rs`.

## Phím

| | Sắc | Huyền | Hỏi | Ngã | Nặng | Bỏ thanh | â ê ô | ơ ư | ă | đ |
|---|---|---|---|---|---|---|---|---|---|---|
| Telex | s | f | r | x | j | z | aa ee oo | ow uw | aw | dd |
| VNI | 1 | 2 | 3 | 4 | 5 | 0 | 6 | 7 | 8 | 9 |
| VIQR | ' | ` | ? | ~ | . | – | ^ | + hoặc * | ( | dd |

Telex: `w` đứng riêng thành `ư` (`tw` → tư). Simple Telex giống Telex nhưng `w` đứng riêng vẫn là `w`. VIQR: `\` giữ nguyên phím kế tiếp.

## Đặt dấu

1. Có chữ mang dấu phụ thì dấu thanh nằm ở chữ đó; `ươ` thì ở `ơ`: tiếng, đường, mưa.
2. Có phụ âm cuối thì ở nguyên âm cuối cùng: toán, huỳnh.
3. Ba nguyên âm thì ở giữa: ngoài, khuỷu.
4. `oa`, `oe`, `uy` không có phụ âm cuối: kiểu cũ hòa, khỏe, thúy (mặc định); kiểu mới hoà, khoẻ, thuý.
5. Còn lại ở nguyên âm đầu: của, mía. `u` của `qu` và `i` của `gi` không tính: quý, già.

Vị trí được tính lại sau mỗi phím.

## uo

- `uow` → `ươ`. Sau h, th, kh thì thành `uơ` (thuở), gõ thêm chữ thì tự thành `ươ` (thương).
- `uwo` tự thành `ươ`; gõ thêm `w` (`uwow`) vẫn là `ươ`.

## Huỷ dấu

Gõ lại phím dấu thì bỏ dấu và trả lại phím đó: `aaa` → aa, `ass` → as, `tesst` → test. Phần còn lại của từ giữ nguyên như gõ.
Riêng `ooo` → oo vẫn bỏ dấu thanh được, vì có vần oong, ooc: `xooong` → xoong.

## Kiểm tra và khôi phục

- Đang gõ: phím dấu chỉ có tác dụng khi chữ còn có thể thành âm tiết tiếng Việt.
- Hết từ (dấu cách, dấu câu, xuống dòng): không đúng âm tiết thì trả về các phím đã gõ. Vần tận cùng c, ch, p, t phải có thanh sắc hoặc
  nặng, nên `look` không thành lôk.
- Không khôi phục: từ đã huỷ dấu, từ có sẵn trong văn bản, từ không có nguyên âm (đc, đt).

## Hạn chế đã biết

- Từ tiếng Anh trùng cách gõ một âm tiết đúng vẫn bị đổi: `dips` → díp. Cách tránh: gõ đúp phím dấu, hoặc tắt tiếng Việt.
- Từ tiếng Anh có phụ âm đôi mất một chữ: `coffee` → cofee (gõ `cofffee`). Lõi không phân biệt được với `tesst` → test nếu không có từ điển.
- `uở` (hiếm) chưa gõ được khi bật kiểm tra âm tiết.
