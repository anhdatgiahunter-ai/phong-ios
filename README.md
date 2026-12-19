# Phong cho iPhone (iOS `.ipa`)

Dự án đóng gói ứng dụng chỉnh ảnh **Phong** (Tiếng Việt 100%, chạy offline không cần mạng) thành file **`Phong-iPhone.ipa`** cho iPhone 13 Pro Max (iOS 15+, arm64).

## Cách lấy file `Phong-iPhone.ipa` (không cần máy Mac)
1. Tạo 1 kho (repository) mới trên GitHub (ví dụ `phong-ios`).
2. Đẩy toàn bộ thư mục này lên GitHub:
   ```bash
   git init
   git add .
   git commit -m "Phong iOS v1.0"
   git branch -M main
   git remote add origin https://github.com/<ten-tai-khoan>/phong-ios.git
   git push -u origin main
   ```
3. Mở trang GitHub của kho đó → bấm tab **Actions** → chọn lần chạy **Build Phong iOS IPA** → đợi khoảng 2–3 phút → kéo xuống mục **Artifacts** để tải **`Phong-iPhone-IPA`** (bên trong có file `Phong-iPhone.ipa`).

## Cách cài `Phong-iPhone.ipa` lên iPhone 13 Pro Max từ Windows
1. Tải và cài **Sideloadly** trên Windows (`https://sideloadly.io/`).
2. Cắm cáp USB kết nối iPhone 13 Pro Max với máy tính (chọn **Tin cậy / Trust** trên iPhone).
3. Mở Sideloadly → kéo thả file `Phong-iPhone.ipa` vào → nhập Apple ID của bạn → bấm **Start**.
4. Trên iPhone: vào **Cài đặt → Cài đặt chung → Quản lý VPN & Thiết bị** → chọn tài khoản của bạn → bấm **Tin cậy (Trust)**.
5. Mở icon **Phong** trên màn hình chính và dùng!
