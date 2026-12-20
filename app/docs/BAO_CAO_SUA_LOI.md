# Báo cáo sửa lỗi: Đi chợ thông minh

- Ngày: 13/12/2026
- Nhánh: `duc-be` (thay đổi chưa commit tại thời điểm viết báo cáo)
- Phạm vi: app Flutter (`lib/`) và backend Node.js (`server/`)

## Tóm tắt

Đã sửa 14 lỗi và bổ sung 4 cải tiến theo góp ý. Không thay đổi cấu trúc database, không cần chạy migration mới.

| Kiểm tra | Kết quả |
| --- | --- |
| Test backend (vitest, chạy trên PostgreSQL thật) | 166/166 đạt |
| Test app (flutter test) | 16/16 đạt |
| `eslint`, `flutter analyze` | Không có cảnh báo |
| Bấm thử bằng Chrome, cỡ máy tính và điện thoại | Các luồng ghi trong báo cáo đều đạt |

Chưa kiểm tra: app Android trên máy thật hoặc máy ảo, tải ảnh lên, thông báo đẩy qua Firebase.

## 1. Lỗi đã sửa

### Đăng nhập và tài khoản

| # | Lỗi | Nguyên nhân | Sau khi sửa |
| --- | --- | --- | --- |
| 1 | Trên điện thoại, đăng xuất xong vẫn kẹt ở trang Tài khoản với tên "Bạn"; rời nhóm cũng bị tương tự | Màn gốc đã đổi nhưng trang đang mở đè lên không được đóng | Tự đóng các trang đang mở, về màn đăng nhập hoặc màn tạo nhóm |
| 2 | Đổi mật khẩu xong, mọi thao tác báo hết phiên nhưng app không đưa về màn đăng nhập | Server hủy mọi token cũ, app vẫn dùng token đó | App tự đăng nhập lại bằng mật khẩu mới. Phiên bị hủy từ nơi khác thì về màn đăng nhập kèm lý do; chỉ mất mạng thì không bị đăng xuất |
| 3 | Thoát màn xác minh email giữa chừng thì không có đường quay lại | Đăng nhập báo chưa xác minh, đăng ký lại báo email đã tồn tại | Màn đăng nhập có nút "Gửi lại mã và xác minh email" |

### Nhóm và quản trị

| # | Lỗi | Nguyên nhân | Sau khi sửa |
| --- | --- | --- | --- |
| 4 | Mời người mới bằng username app hiển thị thì không tìm thấy | Tài khoản chưa đặt username, app tự hiện phần trước @ của email | Hiện email đầy đủ để mời; trang Tài khoản ghi "Chưa đặt username" |
| 5 | Admin chưa có nhóm thì không vào được trang Quản trị | App bắt mọi tài khoản phải có nhóm trước | Màn tạo nhóm có nút "Vào trang Quản trị" cho admin |
| 6 | Nhật ký quản trị lệch 7 tiếng | Hiển thị nguyên giờ UTC của server | Hiển thị theo giờ của máy |

### Tủ lạnh và đi chợ

| # | Lỗi | Nguyên nhân | Sau khi sửa |
| --- | --- | --- | --- |
| 7 | Nhập số lượng "2,5" khi đi chợ bị lưu thành 1 mà không báo; ở tủ lạnh báo nhầm "phải lớn hơn 0" | App chỉ đọc được dấu chấm | Nhận cả "2,5" và "2.5"; số không hợp lệ thì báo lỗi |
| 8 | Nhập thực phẩm chưa có trong danh mục thì bị từ chối | App không có bước tạo thực phẩm | Hỏi chọn món gần giống hoặc tạo mới ngay, ở Tủ lạnh, Đi chợ và Công thức |
| 9 | Chọn "Không có hạn" báo "Đã lưu" nhưng hạn cũ vẫn còn; xóa trắng ghi chú cũng vậy | App không gửi giá trị trống, server không có cách xóa | Xóa được hạn dùng và ghi chú |
| 10 | "Đã dùng hết" bị thống kê là "bỏ đi" | Mọi lần xóa khỏi tủ đều ghi là bỏ đi | Tách hai nút "Đã dùng hết" và "Bỏ đi (hỏng, hết hạn)", thống kê riêng |

### Bữa ăn và công thức

| # | Lỗi | Nguyên nhân | Sau khi sửa |
| --- | --- | --- | --- |
| 11 | Đổi món "Trứng chiên cà chua" thành "Pizza", bấm đã nấu vẫn bị trừ trứng và cà chua | Đổi tên món nhưng vẫn giữ liên kết công thức cũ | Đổi món thì bỏ hoặc thay liên kết công thức |
| 12 | Trang công thức báo "Đủ hết" dù số lượng trong tủ không đủ | Chỉ so tên nguyên liệu | So cả số lượng, có quy đổi đơn vị (1 hộp trứng = 10 quả) |
| 13 | Đồ hết hạn được coi là thiếu nhưng khi nấu vẫn bị trừ | App và server tính khác nhau | Khi nấu bỏ qua đồ đã hết hạn |
| 14 | Thiếu nguyên liệu khi nấu thì hiện câu kỹ thuật "Gửi force=true…" | App hiện nguyên thông báo của server | Hỏi "Vẫn nấu khi thiếu đồ?" và liệt kê món thiếu |

## 2. Cải tiến theo góp ý

1. **Hoàn tất đi chợ rồi mới vào tủ lạnh.** Tick chỉ đánh dấu "đã lấy". Bấm "Hoàn tất đi chợ" và xác nhận thì món đã lấy mới vào tủ; món chưa lấy ở lại danh sách. Sửa được tên món, số lượng, đơn vị trước khi hoàn tất.
2. **Gợi ý món trong Bữa ăn.** Có nút "Gợi ý món" dựa trên đồ trong tủ. Form thêm món ghi rõ "đủ đồ" hoặc "thiếu n".
3. **Báo đủ/thiếu nguyên liệu và đề xuất đi chợ.** Mỗi món báo "Đủ nguyên liệu", "Thiếu…" hoặc "Chờ đi chợ". Thêm được phần thiếu của một món hoặc cả tuần vào danh sách đi chợ. Hai món dùng chung nguyên liệu không cùng được tính là đủ.
4. **Xem công thức từ Bữa ăn.** Bấm vào món, chọn "Xem công thức".

## 3. Thay đổi hành vi cần biết

- Món xếp từ công thức mặc định tính đủ khẩu phần của công thức. Trước đây mặc định 1 phần, nên công thức 2 người chỉ trừ một nửa nguyên liệu. Món đã xếp từ trước giữ nguyên số phần cũ.
- Trạng thái đủ/thiếu chỉ có ở món có công thức, chưa nấu, từ hôm nay trở đi. Món tự gõ tên không có.
- Món vào tủ sau khi đi chợ chưa có hạn dùng, cần tự đặt trong Tủ lạnh.

## 4. Thay đổi API

| API | Thay đổi |
| --- | --- |
| `PUT shopping/task/pick/` | Mới (#67): đánh dấu đã lấy, chưa vào tủ lạnh |
| `POST shopping/finish/` | Mới (#68): đưa các món đã lấy vào tủ lạnh |
| `PUT meal/` | `newRecipeId: null` bỏ liên kết công thức |
| `PUT fridge/` | `newExpiryDate: null`, `newNote: null` xóa hạn dùng, ghi chú |
| `DELETE fridge/` | `used: true` ghi là đã dùng hết; mặc định vẫn là bỏ đi |
| `POST meal/cook/` | Không trừ vào đồ đã hết hạn |

`PUT shopping/task/done/` giữ nguyên để tương thích. Chi tiết: `server/docs/api.md`, Swagger và Postman đã cập nhật.

App bản mới cần backend bản mới. Khi deploy, cập nhật backend trước rồi mới đến app.

## 5. Cách kiểm tra lại bằng tay

Tài khoản: `demo@dicho.local`, `minh@dicho.local`, `admin@dicho.local`, mật khẩu `123456`.

| Luồng | Các bước | Kết quả mong đợi |
| --- | --- | --- |
| Đi chợ | Thêm món với số lượng `2,5`, tick, mở Tủ lạnh; quay lại bấm "Hoàn tất đi chợ" | Trước khi hoàn tất tủ chưa có món; sau đó có 2.5 |
| Món mới | Thêm "Nấm rơm" vào danh sách đi chợ | Hỏi tạo mới, tạo xong món có trong danh sách |
| Bữa ăn | Bấm "Gợi ý món", chọn một món thiếu đồ, bấm "Mua nguyên liệu còn thiếu" | Danh sách đi chợ có phần thiếu, món chuyển sang "Chờ đi chợ" |
| Đổi món | Đổi một món có công thức thành "Pizza" | Không còn trạng thái nguyên liệu và nút "Đã nấu xong" |
| Hạn dùng | Sửa một món, chọn "Không có hạn", lưu | Thẻ món ghi "Không có hạn" |
| Đăng xuất | Thu cửa sổ dưới 900px, vào Tài khoản, đăng xuất | Về thẳng màn đăng nhập |
| Đổi mật khẩu | Đổi mật khẩu rồi mở Thống kê | Dùng tiếp bình thường |
| Quản trị | Đăng nhập admin, bấm "Vào trang Quản trị", mở Nhật ký | Vào được, giờ khớp với máy |
