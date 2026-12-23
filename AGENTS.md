# tVKey – quy ước phát triển

Dành cho người và AI (Codex, Claude Code…). Trả lời, chú thích mã, commit bằng tiếng Việt.

## Lệnh

| Việc | Lệnh |
|---|---|
| Kiểm thử lõi | `cargo test` |
| Kiểm mã | `cargo fmt --check` và `cargo clippy --all-targets -- -D warnings` |
| Dựng web | `bash scripts/build-web.sh` |
| Dựng bản Windows | `cargo build --release -p tvkey-ffi` rồi `lazbuild desktop/tvkey.lpi` (chép `tvkey.dll` cạnh exe) |
| Gõ thật trên Windows | `pwsh tests/windows.ps1 <thư mục có tVKey.exe> <thư mục ảnh>` – CI chạy ở job `windows-app` |
| Chuỗi giao diện máy tính | `python3 desktop/scripts/i18n.py`, dịch `desktop/lang/en.po`, rồi `--check` |
| Biểu tượng, logo | `bash desktop/scripts/build-assets.sh` |
| Gõ thật bằng Chromium | `node tests/web.mjs` (dựng web trước; cần Playwright) |

## Cấu trúc

| Thư mục | Vai trò |
|---|---|
| `crates/tvkey-core` | Lõi. `chars` ghép / tách chữ · `syllable` âm tiết, vị trí dấu · `method` bảng phím · `engine` máy gõ |
| `crates/tvkey-tools` | Công cụ văn bản: `charset` bảng mã · `money` số tiền · `lunar` âm lịch · `rescue` cứu chữ · `suggest` gợi ý |
| `crates/tvkey-ffi` | C ABI + WebAssembly, `include/tvkey.h` |
| `desktop` | Bản Windows (Lazarus, tGKIT). `tvk_hook` móc phím, luồng riêng · `tvk_hint` cửa sổ gợi ý · `tvk_main` cài đặt, khay · `tvk_conf` JSON |
| `web/playground` | Bản web; `tvkey.js` là phần gắn vào ô nhập, sẽ thành Web SDK |
| `tests/ffi`, `tests/web.mjs` | Gọi lõi từ C, Pascal; gõ thật trên trình duyệt |

## Luật không được phá

1. **Lõi độc lập.** `tvkey-core` và `tvkey-tools` không thêm thư viện ngoài, không `unsafe`, không đọc tệp / mạng / đồng hồ. Thứ cần từ hệ điều hành
   thì vỏ truyền vào.
2. **Thuật toán chỉ nằm ở lõi.** Vỏ từng nền tảng không tự xử lý dấu; thiếu gì thì thêm vào lõi kèm kiểm thử.
3. **Không ghi, không gửi phím gõ** – kể cả nhật ký gỡ lỗi, báo lỗi tự động. Ô mật khẩu: gọi `tvk_reset` và cho phím đi thẳng.
4. **Đổi hành vi gõ** thì sửa `docs/quy-tac-go.md` và thêm ca kiểm thử vào `tests/typing.rs` trong cùng commit. Công cụ văn bản: `docs/cong-cu.md` và
   `crates/tvkey-tools/tests/tools.rs`.
5. **Đổi C ABI** thì sửa cả `lib.rs` lẫn `tvkey.h`; thay đổi không tương thích phải tăng `tvk_abi_version`.
6. **Giấy phép.** Không chép mã / từ điển của UniKey, OpenKey, ibus-bamboo, hunspell-vi… Dữ liệu ngoài phải ghi rõ nguồn và giấy phép.
7. **Không khẳng định quá mức.** Tính năng chưa chạy trên máy thật thì không ghi là đã có.

## Thương hiệu

Tên hiển thị **tVKey**: chữ `t` đỏ `#F87171` nền sáng / vàng `#FDE047` nền tối, `VKey` xanh `#3d9bff`. Phông Chakra Petch (tiêu đề, nút) +
Exo 2 (nội dung). Giao diện có tiếng Việt và tiếng Anh. App máy tính theo tGKIT, liên kết app theo tkit-link (bản gốc ở `tinsoftware/tFolderAudit`).
