# Đi chợ thông minh, app Flutter

Một bộ code, hai bố cục tự đổi theo màn hình: từ 900px trở lên là bản máy tính (thanh bên),
nhỏ hơn là bản điện thoại (thanh dưới). Backend nằm ở thư mục gốc repo.

## Chạy trên máy

Chạy backend trước (xem [README backend](../README.md)), rồi trong thư mục này:

```bash
flutter pub get
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:3000/it4788
```

Điện thoại cùng Wi-Fi: chạy `flutter run -d web-server --web-hostname 0.0.0.0 --web-port 8080
--dart-define=API_BASE_URL=http://<IP máy>:3000/it4788` rồi mở `http://<IP máy>:8080` trên điện thoại.

Tài khoản demo (sau `npm run db:setup`): `demo@dicho.local` / `123456`.

## Deploy web lên Vercel

- Root Directory: `app`. Framework Preset: Other. Các lệnh build đã khai báo trong `vercel.json`.
- Environment Variable: `API_BASE_URL` = địa chỉ backend, kết thúc bằng `/it4788`
  (vd `https://di-cho-api.onrender.com/it4788`). Thiếu biến này thì build dừng và báo lỗi.
- Lần build đầu mất vài phút vì phải tải Flutter SDK.

APK Android: `flutter build apk --release --dart-define=API_BASE_URL=<địa chỉ backend>`.

Hướng dẫn trình bày (thông báo đẩy, điện thoại, offline): [docs/HUONG_DAN_DEPLOY_DEMO.md](docs/HUONG_DAN_DEPLOY_DEMO.md).
