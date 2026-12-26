# Lộ trình

Chỉ đánh dấu xong khi đã chạy trên máy thật hoặc CI của đúng nền tảng đó.

## 1. Nền móng
- [x] Lõi Rust: Telex, Simple Telex, VNI, VIQR; âm tiết; khôi phục; gõ tắt cơ bản
- [x] C ABI, WebAssembly
- [x] Bản web gõ thử
- [x] Lõi công cụ: chuyển bảng mã, cứu chữ, số tiền thành chữ, ngày âm lịch (đã có trên bản web)
- [ ] Người dùng thật gõ thử, sửa theo phản hồi

## 2. Máy tính
- [x] **Windows** portable, phát hành 0.2.0: khay hệ thống, phím tắt Việt / Anh, loại trừ ứng dụng, gõ tắt, gợi ý, cứu chữ, bảng mã (CI gõ thật trong ô nhập Windows và Edge)
- [ ] Windows: thử tay nhớ theo ứng dụng, khởi động cùng máy, Word, Excel, VS Code, Windows Terminal, Zalo; tự cập nhật; tkit-link; logo chính thức; ký số
- [ ] **Linux** IBus, rồi Fcitx5
- [ ] **macOS** InputMethodKit (cần tài khoản Apple Developer để ký và công chứng)
- [ ] Windows TSF (cần chứng thư ký số)

Xong khi: gõ đúng trong Word, Excel, Chrome, Edge, VS Code, Windows Terminal, Zalo trên máy thật.

## 3. Di động
- [ ] **Android** bàn phím QWERTY, số, ký hiệu; sáng / tối; chiều cao phím
- [ ] **iOS / iPadOS** (cần tài khoản Apple Developer)
- [ ] Gợi ý từ – cần nguồn dữ liệu từ có giấy phép phù hợp

## 4. Mở rộng
- [x] Địa chỉ cũ → địa chỉ mới: gợi ý khi gõ và đổi cả danh sách (web, Windows)
- [x] Làm sạch dữ liệu, chính tả chắc chắn (web, Windows)
- [ ] Hỏi / ngã, s / x, ch / tr theo từ ghép: cần danh sách từ có giấy phép phù hợp
- [ ] Địa chỉ mới → cũ
- [ ] Tiện ích trình duyệt, Web SDK · gõ tắt nâng cao (biến ngày giờ, vị trí con trỏ) · clipboard (mặc định tắt) · đồng bộ mã hoá đầu cuối
- [ ] ChromeOS: chỉ làm sau khi thử được API trên máy thật

## 5. Thông minh
- [ ] Đoán từ, vuốt để gõ, AI theo yêu cầu, giọng nói. Tất cả tuỳ chọn, không ảnh hưởng gõ cơ bản khi không có mạng.
