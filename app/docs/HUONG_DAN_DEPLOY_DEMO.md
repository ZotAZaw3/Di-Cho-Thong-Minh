# Deploy và trình bày app Đi chợ thông minh

Nhánh: `1212-funny-moment`. App Flutter có 2 bố cục tự đổi theo chiều rộng màn hình:
từ 900px trở lên là bản máy tính (thanh bên), nhỏ hơn là bản điện thoại (thanh dưới).

## 1. Chạy demo ngay trên máy, mở bằng điện thoại cùng Wi-Fi

Cách nhanh nhất để trình bày, không cần server thật.

```powershell
# Cửa sổ 1: backend (đọc server/.env, đang trỏ Supabase)
cd D:\MP\da-nen-tang\server
npm run dev

# Cửa sổ 2: web app, mở cho cả mạng LAN. Thay 192.168.100.176 bằng IP máy (ipconfig → IPv4)
cd D:\MP\da-nen-tang
flutter run -d web-server --web-hostname 0.0.0.0 --web-port 8080 --dart-define=API_BASE_URL=http://192.168.100.176:3000/it4788
```

- Máy tính: mở http://localhost:8080.
- Điện thoại (cùng Wi-Fi): mở http://192.168.100.176:8080. Lần đầu Windows hỏi tường lửa cho
  `node` và `dart` thì bấm Allow (Private network).
- Trên điện thoại: menu trình duyệt → "Thêm vào màn hình chính" để có biểu tượng như app thật.
- Tài khoản demo: `demo` (thành viên nhóm Gia đình Demo), `admin@dicho.local` cho trang Quản trị.

## 2. Deploy thật

### Backend (thư mục `server/`)

Cách A, VPS có Docker (đã có sẵn `Dockerfile` và `docker-compose.yml`):

```bash
cd server
cp .env.example .env        # điền DATABASE_URL, DIRECT_URL, SUPABASE_*, JWT_SECRET...
docker compose up -d --build
docker compose run --rm api npm run db:migrate
```

Nginx trên VPS proxy `/it4788/` → `127.0.0.1:3000`, bật HTTPS bằng certbot.

Cách B, không có VPS: Render hoặc Railway, tạo Web Service từ repo, Root Directory = `server`,
dùng Dockerfile, chép các biến trong `.env` vào phần Environment. Không commit `.env`.

### Web app

```bash
flutter build web --release --dart-define=API_BASE_URL=https://<ten-mien>/it4788
```

Thư mục `build/web` là web tĩnh: đặt cùng Nginx ở trên (location `/`), hoặc kéo thả lên
Netlify / Vercel / Firebase Hosting.

### Android (APK)

Máy này chưa có Android SDK: cài Android Studio một lần (nó tự cài SDK), rồi:

```bash
flutter build apk --release --dart-define=API_BASE_URL=https://<ten-mien>/it4788
```

File ra ở `build/app/outputs/flutter-apk/app-release.apk`, gửi qua Zalo/Drive để cài lên điện thoại.
Nếu chỉ test trong LAN thì thay URL bằng `http://<IP máy>:3000/it4788` (manifest đã cho phép http).
iOS cần máy Mac + Xcode.

## 3. Trình bày thông báo đẩy

Hiện tại server dùng `PUSH_DRIVER=log`: thông báo được tạo, gửi tới thiết bị đã đăng ký
và in ra log server, đồng thời hiện trong chuông thông báo của app. Kịch bản demo:

1. Thêm vào tủ lạnh một món hết hạn ngày mai (Tủ lạnh → Thêm vào tủ → chip "+1 ngày").
2. Chạy job nhắc hạn ngay, không cần đợi 8:00 sáng:

   ```powershell
   cd D:\MP\da-nen-tang\server
   node --env-file=.env -e "import('./src/jobs/expiryReminder.js').then(m=>m.runExpiryReminder()).then(n=>{console.log('Tao', n, 'thong bao');process.exit(0)})"
   ```

3. Trong vòng 1 phút, cửa sổ backend in dòng `[push:log] 1 thiết bị · ... sắp hết hạn`
   (chỉ với tài khoản đã đăng ký thiết bị qua `PUT /it4788/user/device/`).
4. Tải lại app: chuông có số đỏ, bấm vào thấy thông báo, bấm "Đánh dấu đã đọc hết".

### Để nổ thông báo thật trên điện thoại (chưa làm)

- Tạo dự án Firebase (tài khoản Google của nhóm), thêm app Android `com.example.smart_grocery`,
  tải `google-services.json` vào `android/app/`.
- App: thêm `firebase_core` + `firebase_messaging`, xin quyền thông báo, lấy token và gọi
  `PUT user/device/` sau khi đăng nhập. Web cần thêm VAPID key và `web/firebase-messaging-sw.js`.
- Server: Project settings → Service accounts → tạo khóa JSON, đặt ngoài repo,
  `PUSH_DRIVER=fcm`, `FIREBASE_SERVICE_ACCOUNT_PATH=<đường dẫn file>`.

Khoảng nửa ngày công sau khi có dự án Firebase.

## 4. Dùng offline (chưa hỗ trợ)

Mọi màn hình hiện cần mạng. Mất mạng thì màn hình báo lỗi kèm nút "Thử lại", không mất dữ liệu
vì dữ liệu nằm trên server. Muốn dùng offline cần:

- Lưu bản sao gần nhất của tủ lạnh, danh sách đi chợ, thực đơn trên máy (`shared_preferences`
  hoặc `hive`) để xem khi mất mạng.
- Hàng đợi thao tác (tick "đã mua", thêm món) và tự gửi lại khi có mạng.
- Bản web: service worker để mở được app khi không có mạng.

Ưu tiên nên làm trước: xem và tick danh sách đi chợ khi ở siêu thị sóng yếu (khoảng 1 ngày công).
