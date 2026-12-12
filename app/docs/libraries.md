# Danh sách thư viện Flutter đã chọn (T01.7 - FE2)

Người phụ trách: Hiệu (FE2) · Trạng thái: **đề xuất, chờ Tiến (FE1) xác nhận**

## 1. Bảng thư viện

| Mục đích | Thư viện | Dùng ở màn / chức năng | Ghi chú |
|---|---|---|---|
| UI | Material 3 (có sẵn trong Flutter, `useMaterial3: true`) | Toàn bộ app | Không cần cài thêm |
| Font chữ | `google_fonts` | Toàn bộ app | Dùng font Be Vietnam Pro (hỗ trợ tiếng Việt). Cần mạng ở lần chạy đầu |
| Biểu đồ | `fl_chart` | Màn Thống kê | Có sẵn biểu đồ cột, đường, tròn |
| Push notification (hiện thông báo) | `flutter_local_notifications` | Nhắc thực phẩm sắp hết hạn, nhắc đi chợ | Hẹn giờ thông báo ngay trên máy, không cần server |
| Push notification (nhận từ server) | `firebase_core`, `firebase_messaging` | Thông báo đẩy từ server | **Chờ nhóm chốt** có dùng Firebase không. Cài đặt thuộc tuần 5, chưa thêm vào lúc này |
| Hiển thị HTML | `flutter_widget_from_html` | Chi tiết công thức (trường `htmlContent`) | Biến chuỗi HTML thành chữ đậm, danh sách, tiêu đề |
| Soạn nội dung công thức | `flutter_quill` | Màn thêm/sửa công thức | **Chưa chắc chắn**: cần thử xem chuyển sang HTML được không. Phương án dự phòng: ô nhập chữ thường, app tự bọc thành HTML |
| Chọn / chụp ảnh | `image_picker` | Thêm thực phẩm (`image`), đổi avatar | Chụp bằng camera hoặc chọn từ thư viện ảnh |
| Hiển thị ảnh từ server | `cached_network_image` | Danh sách thực phẩm, tủ lạnh | Lưu tạm ảnh, có ảnh chờ khi đang tải |
| Lịch | `table_calendar` | Màn Lịch bữa ăn | Xem theo ngày và tuần |
| Định dạng ngày giờ | `intl` | Hạn dùng, lịch bữa ăn | Hiển thị ngày kiểu Việt Nam |

## 2. Cách thêm vào project

Chạy các lệnh sau trong thư mục project Flutter (bản mới nhất, không cần ghi phiên bản):

```bash
flutter pub add google_fonts fl_chart flutter_local_notifications
flutter pub add flutter_widget_from_html image_picker cached_network_image
flutter pub add table_calendar intl flutter_quill
flutter pub get
```

Sau khi chạy `pub get` thành công, mở `pubspec.yaml` và điền phiên bản thực tế vào cột bên dưới.

| Thư viện | Phiên bản |
|---|---|
| google_fonts | (điền sau) |
| fl_chart | (điền sau) |
| flutter_local_notifications | (điền sau) |
| flutter_widget_from_html | (điền sau) |
| image_picker | (điền sau) |
| cached_network_image | (điền sau) |
| table_calendar | (điền sau) |
| intl | (điền sau) |
| flutter_quill | (điền sau) |

## 3. Theme

- File: `lib/app/theme/app_theme.dart`
- Màu chính: xanh lá `#2E7D32` (chủ đề thực phẩm)
- Màu trạng thái hạn dùng: cam đậm `#B45309` (sắp hết hạn), đỏ đậm `#B91C1C` (đã hết hạn)
- Font: Be Vietnam Pro
- Dùng trong `main.dart`: `theme: AppTheme.light`

## 4. Việc còn lại

- [ ] Tiến xác nhận danh sách, đặc biệt các mục trùng với phần của FE1
- [ ] Nhóm chốt có dùng Firebase (push từ server) hay chỉ dùng thông báo cục bộ
- [ ] Thử `flutter_quill` chuyển được sang HTML hay dùng phương án dự phòng
- [ ] Điền phiên bản sau khi chạy `flutter pub get`
