# Đi chợ thông minh, app Flutter

Giao diện lấy từ nhánh `dicho` (Tiến) trên GitLab: Hôm nay, Đi chợ, Tủ lạnh, Thực đơn, Công thức
(chi tiết món, khẩu phần, nấu và trừ tủ, mua phần thiếu, lịch sử nấu), Báo cáo, Gia đình và Quản trị.
Từ 900px trở lên là bản máy tính (thanh bên), nhỏ hơn là bản điện thoại (thanh dưới).
Backend nằm ở thư mục gốc repo.

## Nối với backend

Màn hình gọi API theo đường dẫn của thiết kế gốc (`api.get('fridge')`, `api.post('cooking')`...).
`lib/backend.dart` dịch từng lời gọi sang API IT4788 của server và đổi dữ liệu trả về cho đúng dạng
màn hình đọc. Một số điểm cần biết:

| Màn hình | Trên server |
| --- | --- |
| Tick món khi đi chợ, "Hoàn tất đi chợ" | `PUT shopping/task/pick`, `POST shopping/finish` |
| Nhập một món vào tủ | `PUT shopping/task/done` |
| "Đã dùng" một phần / dùng hết | `PUT fridge` giảm số lượng / `DELETE fridge` với `used: true` (đều tính là tiêu thụ) |
| Sắp hết hạn | `GET fridge`, lọc món có `status = expiring` |
| Đủ/thiếu nguyên liệu, khẩu phần, "Mua phần thiếu" | Tính trong app từ `recipe`, `food` (đơn vị quy đổi) và `fridge`; đồ hết hạn không tính |
| Bắt đầu nấu / Đã nấu xong / Hủy / Lịch sử nấu | Thêm món vào bữa hiện tại hôm nay (`POST meal`), `POST meal/cook`, `DELETE meal`; lịch sử lấy từ lịch ăn |
| Quản trị › Thực phẩm chung | `admin/food` (danh mục chung cho mọi gia đình) |

Server chưa có nhãn công thức, độ khó, hẹn giờ từng bước và ảnh công thức bằng link, nên các phần
này đang ẩn (`Backend.recipeExtras = false`).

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
