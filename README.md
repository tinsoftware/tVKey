# tVKey

**Gõ tiếng Việt, mọi nền tảng.** Bộ gõ tiếng Việt của [tinsoftware](https://tinsoftware.net), thuộc bộ tKit.

> Trạng thái: **giai đoạn 2 – máy tính**. Đã có lõi gõ, bản web gõ thử và [bản Windows 0.3.0](https://github.com/tinsoftware/tVKey-releases/releases/latest). **Chưa có** bản cho macOS, Linux, Android, iOS.

## Đã có

- Kiểu gõ Telex, Simple Telex, VNI, VIQR; gõ dấu tự do; đặt dấu kiểu cũ (hòa) hoặc mới (hoà).
- Kiểm tra cấu trúc âm tiết; từ không phải tiếng Việt (`windows`, `meeting`) tự trả về như đã gõ.
- Xoá lùi và quay lại sửa dấu từ cũ; gõ tắt cơ bản; Unicode dựng sẵn và tổ hợp.
- **Gõ ra kết quả:** `500k` → *Năm trăm nghìn đồng*, `rằm tháng giêng 2027` → *Thứ Bảy, 20/02/2027*. Gợi ý, nhấn Tab mới chèn.
- **Cứu chữ:** lỡ gõ `tieengs vieetj` khi quên bật bộ gõ, bấm một nút là thành *tiếng việt*.
- **Địa chỉ mới:** gõ `P. Bến Nghé, Q.1` ra *Phường Sài Gòn, Thành phố Hồ Chí Minh*; đổi cả danh sách từ Excel.
- **Làm sạch dữ liệu:** họ tên, số điện thoại, ngày, số tiền, mã số thuế, dòng trùng; sửa lỗi chính tả thường gặp.
- **Chuyển bảng mã:** Unicode dựng sẵn / tổ hợp, TCVN3 (ABC), VNI Windows, VIQR; sửa UTF-8 lỗi hiển thị; tự nhận biết bảng mã nguồn.
- Một lõi Rust không phụ thuộc thư viện ngoài, gọi được từ C, Free Pascal, JavaScript (WebAssembly).
- Không mạng, không tài khoản, không ghi nhật ký phím gõ.

## Dùng thử trên web

```bash
bash scripts/build-web.sh
```

Mở `dist/tvkey-playground.html` bằng trình duyệt. Cần Rust kèm target `wasm32-unknown-unknown` và Node.js.

## Phát triển

```bash
cargo test
```

| Đọc gì | Ở đâu |
|---|---|
| Quy ước cho người và AI (Codex, Claude) | [AGENTS.md](AGENTS.md) |
| Kiến trúc, vì sao chọn công nghệ này | [docs/kien-truc.md](docs/kien-truc.md) |
| Quy tắc gõ mà lõi phải tuân theo | [docs/quy-tac-go.md](docs/quy-tac-go.md) |
| Bản Windows | [docs/huong-dan-windows.md](docs/huong-dan-windows.md) |
| Bảng mã, địa chỉ mới, số tiền, âm lịch, cứu chữ | [docs/cong-cu.md](docs/cong-cu.md) |
| Lộ trình và tiêu chí xong từng giai đoạn | [docs/lo-trinh.md](docs/lo-trinh.md) |

---

**Vietnamese typing. Everywhere.** tVKey is a Vietnamese input method by tinsoftware. This repository currently holds the shared
Rust engine (Telex, Simple Telex, VNI, VIQR), text tools (legacy charset conversion, amounts in words, lunar dates, old-to-new addresses, data clean-up), the C ABI and a WebAssembly playground. [Windows 0.3.0](https://github.com/tinsoftware/tVKey-releases/releases/latest) is available ([guide](docs/user-guide-windows.md)); other native apps are not available yet.
