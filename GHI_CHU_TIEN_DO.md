# Nhật ký tiến độ dự án **Phong** (19/12/2026)

## 1. Những gì đã hoàn thành hôm nay

### A. Bản Desktop Windows (`Phong` từ mã nguồn LightCraft)
- **Thư mục mã nguồn:** [lightcraft-src](file:///c:/Users/DAT/Downloads/lightcraft-src)
- **File chạy đã build:** [lightcraft.exe](file:///c:/Users/DAT/Downloads/lightcraft-src/target/debug/lightcraft.exe)
- **Đã cài đặt sẵn công cụ trên Windows:** Git (`2.56.1`), Rust & Cargo (`1.100.1`), Visual Studio 2022 C++ Build Tools, `wasm32-unknown-unknown`, `wasm-bindgen 0.2.129`.
- **Đã chỉnh sửa:** Đổi tên app thành **Phong** và chuyển mặc định **Tiếng Việt 100%** (kèm đồng bộ tên Phong trong `vi.json` & `vi-formats.json`).

### B. Dự án iOS `.ipa` cho iPhone 13 Pro Max (`Phong-iOS`)
- **Thư mục dự án (đã commit Git đầy đủ):** [Phong-iOS](file:///c:/Users/DAT/Downloads/Phong-iOS)
- **Cấu trúc chính:**
  - [PhongApp.swift](file:///c:/Users/DAT/Downloads/Phong-iOS/Sources/PhongApp.swift) & [ContentView.swift](file:///c:/Users/DAT/Downloads/Phong-iOS/Sources/ContentView.swift): App SwiftUI chạy offline 100%, đã tối ưu **Safe Area cho tai thỏ & thanh Home** iPhone 13 Pro Max, tích hợp **Apple Vision AI (`VNDetectFaceLandmarksRequest`)** & chia sẻ/lưu ảnh iOS.
  - [WebBundle/index.html](file:///c:/Users/DAT/Downloads/Phong-iOS/WebBundle/index.html): Giao diện di động chuẩn **Lightroom Mobile + Xingtu + VSCO**, gồm:
    - **20 Bộ lọc màu chuẩn hãng & xu hướng:**
      - *Fujifilm:* Classic Chrome, Classic Neg, Provia Std, Velvia 50, Pro Neg Hi, Fuji Acros.
      - *Kodak:* Portra 400, Gold 200, ColorPlus, Ektar 100, Tri-X 400.
      - *Máy ảnh Hot:* **Trắng Hồng**, **Boy Phố**, Ricoh GR Positive, Leica M, CineStill 800T, Sony CCD, Canon G7X, Nắng Nhật, Ilford HP5.
    - **Làm đẹp & Makeup (AI 478 điểm offline):** Tích hợp mô hình **MediaPipe Face Landmarker** ([mediapipe/](file:///c:/Users/DAT/Downloads/Phong-iOS/WebBundle/mediapipe)) nhận diện khuôn mặt người thật 478 điểm — hỗ trợ **Mịn da, Trắng da, Bóp mặt, Chỉnh mũi, Tóc dày, Mắt to**, **6 Tone Makeup** (*Douyin, Hàn Quốc, Thái Lan, Âu Mỹ, Ngọt Ngào, Tự nhiên*), **Son môi** (tách khoang miệng), **Má hồng, Lông mày, Lông mi**, kèm khung căn chỉnh tay.
    - **Lightroom Pro:** **Biểu đồ RGB trực tiếp (`📊`)**, **6 thanh Ánh sáng** (Phơi sáng, Tương phản, Vùng sáng, Vùng tối, Vùng trắng, Vùng đen), **Đường cong Tone Curve 4 kênh (RGB/Đỏ/Lá/Dương)**, **Trộn màu HSL 8 dải màu** (Sắc độ, Bão hòa, Độ sáng), **Khử sương (Dehaze)**, **Cắt xoay** nhiều tỉ lệ.
  - [build-ipa.yml](file:///c:/Users/DAT/Downloads/Phong-iOS/.github/workflows/build-ipa.yml): Workflow GitHub Actions tự động build ra file **`Phong-iPhone.ipa`** trên máy macOS miễn phí.

---

## 2. Việc làm tiếp ngày mai
1. **Đăng nhập GitHub** và tạo 1 repository mới (ví dụ `phong-ios`).
2. **Đẩy thư mục `Phong-iOS` lên GitHub** để GitHub Actions tự động biên dịch file **`Phong-iPhone.ipa`**.
3. **Tải `Phong-iPhone.ipa`** từ tab Actions → Artifacts và cài lên **iPhone 13 Pro Max** bằng **Sideloadly** trên Windows.
4. *(Tùy chọn)* Tinh chỉnh thêm tính năng mới nếu bạn muốn trước khi xuất `.ipa`.

## 3. Cách mở lại nhanh bản demo ngày mai
- Mở lại cuộc trò chuyện này (Antigravity tự động lưu toàn bộ lịch sử chat) và nhắn: *"Mở lại demo Phong iPhone"* hoặc *"Đẩy Phong-iOS lên GitHub build ipa"*.
