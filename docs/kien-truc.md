# Kiến trúc và lựa chọn công nghệ

```
 vỏ từng nền tảng (mã gốc của hệ điều hành)      Windows · macOS · Linux · Android · iOS · Web
                    │  tvkey.h (C ABI) / WebAssembly
              tvkey-tools (Rust)                 bảng mã, số tiền, âm lịch, cứu chữ
              tvkey-core (Rust)                  phím vào → xoá mấy ký tự, chèn chữ gì
```

Lõi trả về *lệnh sửa* chứ không tự gõ, nên cùng một lõi dùng được cho cả cách chèn thẳng (Windows, web) lẫn cách
có vùng soạn thảo riêng (macOS, Linux, di động – dùng `tvk_word`).

## Quyết định

| Phần | Chọn | Vì sao | Đã cân nhắc |
|---|---|---|---|
| Lõi | **Rust**, không thư viện ngoài | Một mã nguồn cho mọi nền tảng; an toàn bộ nhớ – quan trọng vì chạy bên trong mọi ứng dụng | C/C++ (dễ lỗi bộ nhớ), Pascal (khó lên iOS / Android / web), Kotlin Multiplatform (kéo theo runtime) |
| Windows, bản đầu | **Móc bàn phím + SendInput**, vỏ Lazarus theo tGKIT | Portable, không cần quyền quản trị, không cần chứng thư số; dùng lại cập nhật, liên kết app, giao diện của bộ tKit | TSF ngay từ đầu |
| Windows, bản cài | **TSF** bằng Rust | Cơ chế chính thức. Microsoft yêu cầu IME bên thứ ba **phải ký số**, không ký thì bị chặn – cần mua chứng thư trước | IMM32 (bị chặn) |
| macOS | **Swift + InputMethodKit** | Cơ chế chính thức, không cần quyền Trợ năng | CGEventTap |
| Linux | **IBus** trước, **Fcitx5** sau | Wayland không cho ứng dụng móc phím toàn cục; đi qua khung bộ gõ là đường đúng, dùng được cả X11 | Móc phím X11 |
| Android | **Kotlin + InputMethodService + JNI**, View thường | Khởi động nhanh, nhẹ; giống tTVKit | Flutter, React Native |
| iOS / iPadOS | **Swift + UIKit**, keyboard extension | Bộ nhớ extension rất ít (Apple không công bố; lập trình viên báo khoảng 50–60 MB) | Flutter, React Native, SwiftUI nặng |
| Web, tiện ích trình duyệt | **JavaScript + WebAssembly** | Chính lõi Rust | Viết lại thuật toán bằng JS (sẽ lệch) |
| ChromeOS | **Chưa cam kết** | `chrome.input.ime` chỉ có trên ChromeOS, và Google từng báo ngừng hỗ trợ (7/2023) rồi xem xét lại; phải thử trên máy thật | |
| Cấu hình, gõ tắt | **JSON** | Dễ sao lưu, đồng bộ, sửa tay | SQLite – chỉ dùng khi làm lịch sử clipboard, từ điển lớn |
| Cài đặt trên máy tính | **Lazarus (tGKIT)** ở Windows / Linux, **SwiftUI** ở macOS | Cùng giao diện với các app tKit; không phải nuôi thêm một bộ cập nhật, một kiểu giao diện | Tauri: hợp lý nếu tVKey đứng riêng ngoài tKit |

## Giới hạn của hệ điều hành cần nói trước với người dùng

- **Windows, bản móc phím:** không gõ được vào cửa sổ chạy quyền quản trị (trừ khi tVKey cũng chạy quyền đó); một số game và phần mềm diệt
  virus có thể chặn.
- **iOS:** ô mật khẩu luôn dùng bàn phím của hệ thống; đồng bộ và mạng cần người dùng bật *Cho phép truy cập đầy đủ*. Bàn phím mở rộng
  không can thiệp được vào bàn phím rời.
- **Windows, TSF:** không được tự làm bàn phím cảm ứng riêng.
- **Web:** trang tự vẽ vùng soạn thảo (Google Docs…) phải làm riêng từng trang.

## Nguồn

- Microsoft: [Input Method Editors – Requirements](https://learn.microsoft.com/windows/apps/design/input/input-method-editors)
- Apple: [Custom Keyboard](https://developer.apple.com/library/ios/documentation/General/Conceptual/ExtensibilityPG/CustomKeyboard.html), [bộ nhớ extension – diễn đàn](https://developer.apple.com/forums/thread/85478)
- Chrome: [chrome.input.ime](https://developer.chrome.com/docs/extensions/reference/api/input/ime), [thông báo ngừng hỗ trợ 7/2023](https://groups.google.com/a/chromium.org/g/chromium-extensions/c/0ybWrEVaE-I)
- Fcitx: [Using Fcitx 5 on Wayland](https://fcitx-im.org/wiki/Using_Fcitx_5_on_Wayland)
