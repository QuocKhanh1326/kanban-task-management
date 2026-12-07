<p align="center">
  <img src="android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png" alt="KBoard Logo" width="88" height="88" />
</p>

<h1 align="center">KBOARD</h1>

<h3 align="center"><em>Ứng dụng quản lý công việc nhóm Offline-First theo mô hình Kanban và Biểu đồ Tiến độ Gantt</em></h3>

<p align="center">
  <a href="https://github.com/QuocKhanh1326/kanban-task-management/actions/workflows/ci.yml">
    <img alt="Flutter CI" src="https://github.com/QuocKhanh1326/kanban-task-management/actions/workflows/ci.yml/badge.svg" />
  </a>
  <img alt="Flutter 3.47.7" src="https://img.shields.io/badge/Flutter-3.47.7-02569B?logo=flutter&logoColor=white" />
  <img alt="Supabase" src="https://img.shields.io/badge/Supabase-PostgreSQL%20%2B%20RLS-3FCF8E?logo=supabase&logoColor=white" />
  <img alt="Platform Android" src="https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white" />
</p>

<p align="center">
  <a href="#tính-năng-nổi-bật">Tính năng</a> •
  <a href="#ảnh-màn-hình">Ảnh màn hình</a> •
  <a href="#cài-đặt-và-chạy-trên-android">Cài đặt</a> •
  <a href="#cấu-hình-dịch-vụ">Cấu hình dịch vụ</a> •
  <a href="#kiến-trúc">Kiến trúc</a> •
  <a href="#kiểm-thử-và-cicd">Kiểm thử &amp; CI/CD</a>
</p>

---

## Giới thiệu

**KBoard** là ứng dụng di động quản lý công việc nhóm xây dựng bằng **Flutter** và **BLoC**, kết hợp **SQLite cục bộ** cùng **Supabase BaaS**. Ứng dụng hỗ trợ làm việc linh hoạt cả trực tuyến lẫn ngoại tuyến, chuyển đổi mượt mà giữa bảng **Kanban** trực quan và **Biểu đồ Tiến độ Gantt** kèm liên kết phụ thuộc công việc và xuất báo cáo **PDF A4 ngang**.

- **Offline-First thực sự** — Đọc dữ liệu tức thì từ SQLite tách biệt theo từng tài khoản; mọi thao tác sửa thẻ, kéo thả và phụ thuộc công việc khi mất mạng đều được xếp hàng và tự động đồng bộ khi có kết nối trở lại.
- **Kanban và Biểu đồ Tiến độ** — Kéo thả thẻ mượt mà bằng thuật toán *Fractional Indexing*, chuyển nhanh sang biểu đồ Gantt theo `Ngày / Tuần / Tháng`, phát hiện vòng lặp và cảnh báo xung đột lịch tự động.
- **Bảo mật 100% tại tầng CSDL** — Phân quyền chặt chẽ cho Chủ bảng, Thành viên, Người quan sát và chế độ xem công khai bằng **PostgreSQL Row Level Security**, không cần dựng máy chủ trung gian.
- **Tự động hóa CI/CD** — Toàn bộ `1.354` ca kiểm thử được chạy tự động qua GitHub Actions cùng quy trình đóng gói `app-release.apk` ARM64.

### Điểm mới nổi bật

- **Biểu đồ Tiến độ Gantt**: Xem tiến độ toàn bảng theo `Ngày / Tuần / Tháng`, thu gọn cột danh sách thẻ, lọc đồng bộ với bảng Kanban và quản lý thẻ chưa đặt ngày.
- **Phụ thuộc công việc**: Chặn vòng lặp phụ thuộc ở cả ứng dụng lẫn PostgreSQL trigger, tự động tô đỏ cảnh báo xung đột lịch khi công việc sau bắt đầu trước hạn công việc trước.
- **Xuất báo cáo PDF A4 ngang**: Lưu trực tiếp tệp PDF có biểu đồ Gantt, bảng tổng hợp chi tiết, hỗ trợ đầy đủ tiếng Việt có dấu và chia sẻ nhanh ngay sau khi lưu.
- **GitHub Actions CI/CD**: Tự động kiểm tra `flutter analyze` và `1.354` ca kiểm thử trên Pull Request, kèm luồng đóng gói APK Release tự động.

---

## Tính năng nổi bật

- **Bảng việc**: Ghim bảng quan trọng, lọc theo trạng thái tất cả, hoạt động, cá nhân, chia sẻ hoặc đã lưu trữ; theo dõi tiến độ hoàn thành và thành viên tham gia.
- **Bảng Kanban**: Tạo và sắp xếp cột quy trình, kéo thả thẻ trong cột hoặc giữa các cột, lọc theo người phụ trách, nhãn màu và hạn chót.
- **Chi tiết thẻ công việc**: Mô tả Markdown, đặt ngày bắt đầu và hạn chót, phân công nhiều người phụ trách, chia nhiều danh sách việc con, thêm ảnh bìa, tệp đính kèm, bình luận nhắc tên đồng đội và liên kết phụ thuộc công việc.
- **Việc của tôi**: Gom toàn bộ thẻ được giao trên mọi bảng, thống kê việc chưa xong, hôm nay hoặc quá hạn, lọc theo bảng và trạng thái hoàn thành.
- **Hoạt động và Thông báo đẩy**: Theo dõi lời mời bảng, nhắc tên, nhắc hạn chót và nhận thông báo đẩy Android qua **Firebase Cloud Messaging**.
- **Chia sẻ và Phân quyền**: Mời qua email hoặc liên kết mời có thời hạn và thu hồi được, hỗ trợ liên kết **xem bảng công khai** chỉ đọc cho người đã đăng nhập.
- **Tài khoản và Giao diện**: Đăng nhập bằng Email, Google hoặc Facebook; khôi phục mật khẩu bằng mã OTP ngay trong ứng dụng; chuyển đổi giao diện **Sáng / Tối / Theo hệ thống**.

---

## Ảnh màn hình

<table>
  <tr>
    <td align="center">
      <a href="screenshots/dashboard-dark.jpg"><img src="screenshots/dashboard-dark.jpg" alt="Bảng việc giao diện Tối" width="210" /></a><br />
      <sub><b>Bảng việc — Tối</b></sub>
    </td>
    <td align="center">
      <a href="screenshots/dashboard-light.jpg"><img src="screenshots/dashboard-light.jpg" alt="Bảng việc giao diện Sáng" width="210" /></a><br />
      <sub><b>Bảng việc — Sáng</b></sub>
    </td>
    <td align="center">
      <a href="screenshots/kanban-board.jpg"><img src="screenshots/kanban-board.jpg" alt="Bảng Kanban" width="210" /></a><br />
      <sub><b>Bảng Kanban</b></sub>
    </td>
    <td align="center">
      <a href="screenshots/gantt-timeline.jpg"><img src="screenshots/gantt-timeline.jpg" alt="Biểu đồ Tiến độ Gantt" width="210" /></a><br />
      <sub><b>Biểu đồ Tiến độ</b></sub>
    </td>
  </tr>
</table>

<table>
  <tr>
    <td align="center">
      <a href="screenshots/my-tasks.jpg"><img src="screenshots/my-tasks.jpg" alt="Việc của tôi" width="240" /></a><br />
      <sub><b>Việc của tôi</b></sub>
    </td>
    <td align="center">
      <a href="screenshots/activity-notifications.jpg"><img src="screenshots/activity-notifications.jpg" alt="Hoạt động và Thông báo" width="240" /></a><br />
      <sub><b>Hoạt động &amp; Thông báo</b></sub>
    </td>
    <td align="center">
      <a href="screenshots/board-members.jpg"><img src="screenshots/board-members.jpg" alt="Thành viên và Chia sẻ bảng" width="240" /></a><br />
      <sub><b>Thành viên &amp; Chia sẻ</b></sub>
    </td>
  </tr>
</table>

<p align="center">
  <a href="screenshots/pdf-report.jpg">
    <img src="screenshots/pdf-report.jpg" alt="Báo cáo tiến độ PDF A4 ngang" width="860" />
  </a><br />
  <sub><b>Báo cáo tiến độ PDF A4 ngang xuất trực tiếp từ tab Tiến độ</b></sub>
</p>

---

## Cài đặt và chạy trên Android

### Yêu cầu môi trường

- **Flutter SDK `3.47.7`** với Dart `^3.13.1`
- **JDK 17** và **Android SDK**
- Thiết bị Android bật gỡ lỗi USB hoặc máy ảo Android

### Khởi chạy nhanh

```powershell
# 1. Tải gói phụ thuộc
flutter pub get

# 2. Tạo tệp cấu hình môi trường từ mẫu nếu chưa có
if (!(Test-Path .env.json)) { Copy-Item .env.example.json .env.json }
```

Điền `SUPABASE_URL` và `SUPABASE_ANON_KEY` của dự án Supabase vào `.env.json`, kiểm tra `android/app/google-services.json` khớp với `applicationId` là `com.example.taks_management_kanban` trong [android/app/build.gradle.kts](android/app/build.gradle.kts), sau đó chạy:

```powershell
# 3. Chạy trên thiết bị Android
flutter run --dart-define-from-file=.env.json
```

> [!NOTE]
> Nếu kết nối nhiều thiết bị cùng lúc, thêm `-d <device-id>` lấy từ lệnh `flutter devices`.

---

## Cấu hình dịch vụ

| Thành phần | Thiết lập khi tự dựng môi trường riêng |
| --- | --- |
| **PostgreSQL, Storage &amp; Realtime** | Khởi tạo từ [supabase/schema_snapshot.sql](supabase/schema_snapshot.sql) và đối chiếu các migration mới trong [supabase/migrations/](supabase/migrations/), bao gồm bảng `card_dependencies` và chính sách RLS. |
| **Xác thực Email, Google &amp; Facebook** | Bật các nhà cung cấp tương ứng trong Supabase Auth; thêm `https://<host>/login-callback` vào **Redirect URLs**; mẫu thư khôi phục mật khẩu cần có `{{ .Token }}` để nhập mã OTP trong ứng dụng. |
| **Thông báo đẩy FCM** | Triển khai Edge Function [supabase/functions/send-push-notification/](supabase/functions/send-push-notification/) kèm bí mật `FIREBASE_SERVICE_ACCOUNT_JSON` và `PUSH_WEBHOOK_SECRET` phía máy chủ. |
| **Android HTTPS App Links** | Tên miền mặc định là `kboard-links.pages.dev` dùng cho liên kết mời, xem bảng và đăng nhập. Khi đổi tên miền riêng, cập nhật đồng bộ `APP_LINK_HOST` trong `.env.json`, `appLinkHost` trong `android/gradle.properties` và triển khai [web_links/](web_links/) với đúng SHA-256 trong `assetlinks.json`. |

---

## Kiến trúc

KBoard tổ chức mã nguồn theo mô hình **Feature-First Clean Architecture**, tách biệt rõ ràng tầng giao diện, tầng nghiệp vụ thuần và tầng dữ liệu đồng bộ ngoại tuyến.

<p align="center">
  <a href="screenshots/architecture.jpg">
    <img src="screenshots/architecture.jpg" alt="Sơ đồ kiến trúc hệ thống KBoard" width="900" />
  </a><br />
  <sub><b>Kiến trúc tổng thể hệ thống KBoard</b></sub>
</p>

### Cấu trúc thư mục chính

| Thư mục / Tệp | Vai trò |
| --- | --- |
| [lib/main.dart](lib/main.dart) · [lib/app/](lib/app/) | Khởi tạo ứng dụng, định tuyến, vòng đời phiên và điều phối Deep Link |
| [lib/core/](lib/core/) | SQLite v9 cục bộ, lưu phiên bảo mật, chủ đề Sáng/Tối và tiện ích dùng chung |
| [lib/features/board/](lib/features/board/) | Bảng việc, Kanban, Biểu đồ Gantt, Phụ thuộc công việc, Xuất PDF, Việc của tôi và Hàng đợi ngoại tuyến |
| [lib/features/auth/](lib/features/auth/) | Đăng nhập Email, Google, Facebook, OTP, hồ sơ và liên kết tài khoản |
| [lib/features/comment/](lib/features/comment/) · [attachment/](lib/features/attachment/) · [notification/](lib/features/notification/) | Bình luận, tệp đính kèm Storage S3 và thông báo đẩy FCM |
| [supabase/](supabase/) | Lược đồ CSDL, migration SQL, kiểm thử RLS và Edge Functions |
| [.github/workflows/](.github/workflows/) | Workflow GitHub Actions cho CI kiểm thử tự động và CD đóng gói APK Release |

---

## Kiểm thử và CI/CD

### Chạy kiểm thử cục bộ

```powershell
# Phân tích tĩnh mã nguồn
flutter analyze --no-pub

# Chạy toàn bộ 1.354 ca kiểm thử
flutter test --no-pub
```

### Tự động hóa GitHub Actions

- **[Flutter CI](.github/workflows/ci.yml)**: Tự động chạy `flutter analyze --no-pub` và toàn bộ `flutter test --no-pub` trên `ubuntu-latest` với Flutter `3.47.7` cho mọi Pull Request và push vào `main`.
- **[Build Release APK](.github/workflows/release-apk.yml)**: Chạy thủ công trên GitHub Actions hoặc tự động khi đẩy tag `v*`; đóng gói `app-release.apk` ARM64, xác minh chứng chỉ ký SHA-256 bằng `apksigner`, tải lên **Artifacts** và tạo **GitHub Release**.

### Đóng gói APK Release trên máy cá nhân

```powershell
flutter build apk --release --target-platform android-arm64 --dart-define-from-file=.env.json
```

Tệp cài đặt xuất ra tại `build/app/outputs/flutter-apk/app-release.apk`.
