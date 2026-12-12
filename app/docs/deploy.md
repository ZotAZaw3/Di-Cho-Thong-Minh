# Kế hoạch deploy

Sản phẩm cần nộp (tuần 12): **file APK** cài được, trỏ về server thật `https://ABC.def/it4788/`. **Không bắt buộc** đưa lên CH Play/App Store.

## 1. App Flutter

### Môi trường (cấu hình 1 lần ở tuần 1, FE1)

Base URL truyền lúc build bằng `--dart-define`, không cần tạo flavor:

```dart
const apiBaseUrl = String.fromEnvironment('API_BASE_URL',
    defaultValue: 'http://10.0.2.2:3000/it4788/'); // 10.0.2.2 = localhost của máy tính, nhìn từ emulator Android
```

| Chạy ở đâu | API_BASE_URL |
|---|---|
| Emulator Android | mặc định `http://10.0.2.2:3000/it4788/` |
| Điện thoại thật cùng Wi-Fi | `http://<IP máy chạy server>:3000/it4788/` |
| Bản nộp / demo | `https://ABC.def/it4788/` |

- Android chặn HTTP (không S) từ API 28 → chỉ cho phép trong bản debug: tạo `android/app/src/debug/AndroidManifest.xml` với `android:usesCleartextTraffic="true"`. Bản release chỉ dùng HTTPS.
- **Chốt `applicationId`** ngay từ đầu (ví dụ `vn.edu.hust.dichotienloi`). Firebase và chữ ký APK đều gắn với nó, đổi về sau rất mất công.

### Firebase / FCM (tuần 5, FE2 + BE2)

1. Tạo project Firebase, thêm app Android với đúng `applicationId`.
2. `dart pub global activate flutterfire_cli` → `flutterfire configure` → sinh `firebase_options.dart` + `google-services.json`. Đây là config công khai, commit được.
3. Thêm `firebase_core`, `firebase_messaging`; gọi `requestPermission()`, vì Android 13+ bắt buộc người dùng cho phép thông báo.
4. Server: tải **service account JSON** (Project settings → Service accounts). File này là **bí mật**: chỉ để trên server, thêm vào `.gitignore`.
5. iOS: cần Mac + tài khoản Apple Developer (99 USD/năm) để có APNs key → nếu không có thì chỉ làm Android.

### Ký và build bản release (tuần 9–10, FE1)

1. Tạo keystore **một lần** và cất ở nơi an toàn (mất key thì không cập nhật đè được APK cũ):
   ```bash
   keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
2. `android/key.properties` (đường dẫn + mật khẩu keystore), thêm vào `.gitignore` → khai báo `signingConfigs.release` trong `android/app/build.gradle(.kts)`, theo hướng dẫn chính thức "Build and release an Android app" của Flutter.
3. Tên app, icon (`flutter_launcher_icons`), tăng `version: 1.0.0+N` trong `pubspec.yaml` mỗi lần phát hành.
4. Build:
   ```bash
   flutter build apk --release --dart-define=API_BASE_URL=https://ABC.def/it4788/
   # → build/app/outputs/flutter-apk/app-release.apk
   ```
   Một APK chung cho mọi máy là đủ để nộp. `--split-per-abi` cho file nhỏ hơn nhưng ra 3 file.

### Phát cho cả nhóm test

- Đơn giản nhất: đăng APK lên **GitHub Releases** của repo (gắn tag `v0.x`). QA và cả nhóm tải về cài thẳng (bật "Cài ứng dụng không rõ nguồn gốc").
- Nếu muốn có thông báo khi có bản mới: Firebase App Distribution (miễn phí, đã có sẵn project Firebase).
- Chỉ thêm CI (GitHub Actions tự build APK khi push tag) nếu việc build tay thấy phiền.

### Checklist trước khi nộp

- [ ] Build với URL `https://ABC.def/it4788/`, cài trên máy thật **khác** máy dev
- [ ] Đăng ký → nhận mã email → xác minh → đăng nhập chạy được với email ngoài team (SMTP riêng đã cấu hình)
- [ ] Nhận được push hết hạn khi app đang tắt
- [ ] Không có key bí mật trong app (chỉ URL API + config Firebase công khai)
- [ ] Project Supabase đang chạy (không bị tạm dừng) trước buổi demo

## 2. Server (T10.2, BE1)

DB và ảnh nằm trên Supabase, nên server **không lưu dữ liệu** → chỉ cần chạy container API.

1. VPS (ví dụ DigitalOcean/Vultr ~5 USD/tháng, hoặc Azure for Students cho sinh viên) + domain `ABC.def`, trỏ bản ghi A về IP của VPS.
2. Cài Docker + Nginx; Nginx `location /it4788/ { proxy_pass http://127.0.0.1:3000; }`; HTTPS bằng `certbot --nginx`.
3. `git pull` → tạo `.env` trên VPS → `docker compose up -d --build`.
4. `npx prisma migrate deploy` trên DB Supabase dùng cho bản nộp.
5. Không dùng hosting free kiểu "ngủ khi không có request" (Render free…): server ngủ thì cron nhắc hết hạn không chạy và request đầu tiên chậm ~30–50 giây.

| Tuần | Việc |
|---|---|
| 1 | FE1: tạo project Flutter, chốt `applicationId`, `API_BASE_URL` |
| 2 | BE1: tạo 2 project Supabase (dev + nộp), cấu hình SMTP Gmail + mẫu email OTP |
| 5 | FE2 + BE2: Firebase, FCM |
| 9 | FE1: keystore, build release thử, phát qua GitHub Releases |
| 10 | BE1: VPS + domain + HTTPS; FE1: APK trỏ server thật (T10.3) |
| 11–12 | Chạy checklist, build APK cuối để nộp |
