# YT Manager (iOS)

Quản lý kênh YouTube theo mail quản lý — bản iPhone/iPad của YT Channel Manager (Windows).
Giao diện: **Mail → Kênh của mail → Thông tin kênh**, mục "Tất cả kênh của tôi" gom mọi kênh theo mail.
Tự cập nhật số liệu mỗi lần mở app. Nhập/xuất file `.json` dùng chung với bản Windows (Google Drive / Tệp).

## 1. Build file .ipa bằng GitHub (miễn phí)

1. Tạo repo mới trên GitHub (private cũng được), upload **toàn bộ** nội dung thư mục này
   (nhớ cả thư mục ẩn `.github`).
2. Vào tab **Actions** → workflow **Build iOS IPA** → **Run workflow** (hoặc tự chạy khi push).
3. Sau ~5–10 phút: tải `YTManager.ipa` ở mục **Releases** (tag `latest-ios`) hoặc trong **Artifacts** của lần chạy.

Nếu build lỗi, mở log của bước "Build (không ký)" và gửi lại cho mình để sửa.

## 2. Cài vào iPhone

File .ipa này **chưa ký**, cần ký bằng Apple ID của bạn khi cài:

**Cách dễ nhất — Sideloadly (Windows/Mac):**
1. Cài Sideloadly (sideloadly.io) và iTunes + iCloud bản tải từ apple.com (Windows).
2. Cắm iPhone vào máy tính, kéo `YTManager.ipa` vào Sideloadly, nhập Apple ID, bấm Start.
3. Trên iPhone: **Cài đặt → Cài đặt chung → VPN & Quản lý thiết bị** → tin cậy Apple ID của bạn.
4. iOS 16+: bật **Cài đặt → Quyền riêng tư & Bảo mật → Chế độ nhà phát triển**, khởi động lại máy.

Lưu ý: Apple ID miễn phí → app **hết hạn sau 7 ngày**, phải cài lại (hoặc dùng AltStore/SideStore để tự gia hạn).
Có tài khoản Apple Developer trả phí ($99/năm) thì hạn 1 năm.

## 3. Dùng lần đầu

1. ⚙ **Cài đặt** → dán **YouTube Data API key** (miễn phí: console.cloud.google.com → bật YouTube Data API v3 → tạo API key).
2. Bấm **＋** → dán link kênh (mỗi dòng 1 link) → nhập mail quản lý → Thêm.
3. **Đồng bộ Google Drive:** ⚙ Cài đặt → "Chọn thư mục Google Drive / iCloud…" → chọn **đúng thư mục Drive mà bản Windows đang dùng**
   (cả hai dùng chung file `YTChannelManager-backup.json`). App tự lưu sau mỗi thay đổi và tự lấy dữ liệu mới khi mở.
   Hoặc nhập 1 lần: dán link file .json trên Drive vào ô "Nhập từ link", hay "Chọn file .json…", hay "Dán nội dung JSON".
4. Chuyển dữ liệu từ máy tính (cách thủ công): bên Windows **Cài đặt → Sao lưu (.json)** (tick kèm API key), gửi file lên Google Drive,
   trên iPhone **Cài đặt → Chọn file sao lưu (.json)** và chọn file đó.
