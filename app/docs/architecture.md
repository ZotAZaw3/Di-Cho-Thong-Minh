# Kiến trúc tổng quan – "Đi chợ tiện lợi"

![Sơ đồ kiến trúc](architecture.png)

Nguồn sơ đồ: `architecture.svg` (sửa trực tiếp, render lại PNG để chèn vào SRS).

## Tech stack

| Thành phần | Công nghệ | Vai trò |
|---|---|---|
| Ứng dụng di động | Flutter (Android, iOS nếu có Mac) | Giao diện; **chỉ gọi API server** (không gọi thẳng Supabase) |
| API server | Node.js + Express, chạy Docker trên VPS sau Nginx (HTTPS) | 49 API + API mở rộng theo tài liệu, format `{code, message, data}`, phân quyền, giới hạn tần suất, ghi log, cron nhắc hết hạn |
| Cơ sở dữ liệu | Supabase PostgreSQL + Prisma | Dữ liệu nghiệp vụ + log; schema tạo bằng Prisma migration |
| Xác thực + email | Supabase Auth (SMTP riêng: Gmail App Password, sau này là Resend) | Đăng ký, mã OTP qua email, đăng nhập, access/refresh token |
| Lưu ảnh | Supabase Storage (bucket public) | Ảnh thực phẩm, ảnh đại diện; DB lưu URL |
| Push notification | Firebase Cloud Messaging (firebase-admin ở server, firebase_messaging ở app) | Nhắc đồ sắp hết hạn (≤ 3 ngày) |

**Vì sao vẫn cần API server khi đã có Supabase:** đề bài chấm "Database server, service server" và bộ 49 API với path, mã phản hồi riêng (`00045`, `00048`…). Vì vậy app chỉ gọi `https://ABC.def/it4788/...`, còn server gọi Supabase ở phía sau. Service role key chỉ nằm trên server.

## Supabase Auth và email

Supabase **có sẵn** dịch vụ gửi mail cho đăng ký, nhưng dịch vụ mặc định trên gói free bị giới hạn:

- Chỉ gửi được **2 email/giờ**.
- Chỉ gửi tới email của thành viên trong team Supabase; email khác sẽ báo lỗi "Email address not authorized".
- Project tạo sau ngày 03/06/2026 **không được sửa mẫu email** khi dùng SMTP mặc định. Mẫu mặc định gửi link chứ không gửi mã 6 số, trong khi API Verify email của mình cần **mã**.

→ Cần cấu hình **SMTP riêng** trong Dashboard → Authentication → SMTP Settings. Đây chỉ là cài đặt, không phải viết code; Supabase vẫn là bên gửi mail.

- Gmail: `smtp.gmail.com:587`, đăng nhập bằng App Password (tài khoản phải bật xác minh 2 bước); khoảng 500 mail/ngày, dùng được ngay.
- Resend: miễn phí 3.000 mail/tháng, nhưng phải xác minh domain mới gửi được cho người khác → chuyển sang Resend sau khi mua domain ở tuần 10.
- Sau khi cấu hình: sửa mẫu "Confirm signup" để dùng `{{ .Token }}` (mã OTP), và nâng giới hạn email trong Auth → Rate Limits (mặc định 30/giờ).

Mapping API trong tài liệu → Supabase Auth (server gọi bằng `supabase-js` với service role key):

| API | Gọi Supabase |
|---|---|
| Register | `auth.signUp({ email, password, options: { data: { name, language } } })` → Supabase gửi mã |
| Send verification code | `auth.resend({ type: 'signup', email })` |
| Verify email (`code`, `token`) | `auth.verifyOtp({ email, token: code, type: 'email' })`; `token` là chuỗi server trả về lúc Register để biết email nào |
| Login | `auth.signInWithPassword` → trả `accessToken`, `refreshToken`; lỗi "Email not confirmed" → `00044` |
| Refresh token | `auth.refreshSession({ refresh_token })` |
| Logout | `auth.admin.signOut(accessToken)` |
| Change password | kiểm tra mật khẩu cũ bằng `signInWithPassword`, rồi `auth.admin.updateUserById` |
| Delete user | `auth.admin.deleteUser(id)` (bảng `profiles` xóa theo `ON DELETE CASCADE`) |
| Middleware Bearer | `auth.getUser(accessToken)` → lấy user id, tra bảng `profiles` để lấy role/group |

Bảng `profiles` (id = `auth.users.id`) chứa name, language, avatar_url, role, fcm_token… Mật khẩu do Supabase hash, server không lưu.

## FCM là gì, có dùng được với Supabase không

**Firebase Cloud Messaging (FCM)** là dịch vụ miễn phí của Google để gửi push notification tới điện thoại (Android trực tiếp; iOS đi qua APNs của Apple).

1. App (plugin `firebase_messaging`) xin quyền thông báo và nhận một **FCM token** riêng cho từng máy.
2. App gửi token lên API (API mở rộng `POST user/device-token/`) → lưu vào `profiles.fcm_token`.
3. Cron hằng ngày trên server tìm đồ hết hạn trong ≤ 3 ngày → lấy token của các thành viên trong nhóm → `firebase-admin` gửi tin qua FCM.
4. FCM chuyển tin tới máy, kể cả khi app đang tắt.

**Dùng được với Supabase:** FCM độc lập với database, Supabase chỉ lưu token. Supabase cũng có hướng dẫn gửi FCM bằng Edge Function + Database Webhook, nhưng nhóm mình gửi từ Express để chỉ có một runtime và BE2 code bằng Node như phần còn lại.

## Vì sao chọn PostgreSQL (Supabase) thay vì MongoDB

Dữ liệu của app gần như toàn là **quan hệ**: User ↔ Group (một trưởng nhóm, nhiều thành viên), Food thuộc Group, FridgeItem/Task/MealPlan/Recipe trỏ tới Food, ShoppingList giao cho một User. Hầu hết API đều cần join nhiều bảng.

1. **Ràng buộc do DB đảm bảo:** `UNIQUE(group_id, name)` cho thực phẩm, `UNIQUE(list_id, food_id)` cho "chống trùng món" (T07.1), khóa ngoại + `ON DELETE CASCADE/RESTRICT` khi xóa thành viên/thực phẩm/danh sách. Hai người thêm cùng một món cùng lúc → DB chặn; MongoDB phải tự kiểm tra trong code và vẫn có thể bị race condition.
2. **Join thay vì dữ liệu nhân bản:** "Edit category/unit by name" chỉ sửa một dòng. Nếu MongoDB nhúng tên category vào từng food thì phải cập nhật mọi bản sao, còn không nhúng thì phải dùng `$lookup` khắp nơi.
3. **Transaction:** "Đánh dấu đã mua → cộng dồn vào tủ lạnh" (T09.1) chỉ cần một câu `INSERT … ON CONFLICT DO UPDATE SET quantity = quantity + …`. Transaction nhiều document của MongoDB cần chạy replica set.
4. **Thống kê, hết hạn, gợi ý món** viết trực tiếp bằng SQL: `GROUP BY`, `date_trunc`, `expired_at <= now() + interval '3 days'`, join nguyên liệu công thức với tủ lạnh.
5. **Khớp báo cáo:** Chương 4 yêu cầu ERD và lược đồ quan hệ; Prisma migration đáp ứng T02.4 "Database tạo được bằng script".

MongoDB mạnh khi schema hay đổi hoặc dữ liệu dạng document độc lập. Ở app này chỉ nội dung HTML của công thức là kiểu document, và cột `TEXT` của Postgres xử lý được.

## Lưu ý khi dùng Supabase free

- Project free bị **tạm dừng nếu không có hoạt động khoảng 1 tuần** → vào lại Dashboard để bật, nhất là trước buổi demo.
- Giới hạn: database 500 MB, Storage 1 GB → ảnh phải resize/nén ở app trước khi upload.
- Free được 2 project: dùng 1 cho dev chung, 1 cho bản nộp/demo.
- Prisma: `DATABASE_URL` dùng pooler port 6543 (`?pgbouncer=true`), `DIRECT_URL` port 5432 cho `prisma migrate`.

## Việc cần chốt / đề xuất sửa API

- Thêm API mở rộng `POST user/device-token/` để lưu FCM token (Login không có trường này) → ghi vào sheet "Đề xuất sửa API", báo BE2 (T05.2).
- Verify email chỉ có `code` + `token`, không có `email` → thống nhất: `token` là chuỗi server trả về lúc Register.

## Cấu trúc thư mục server

```
server/
├── docker-compose.yml     # chỉ chạy api (DB, ảnh nằm trên Supabase)
├── Dockerfile
├── .env.example           # copy thành .env, điền key Supabase
├── package.json           # npm run dev → chạy local, tự reload
└── src/
    ├── index.js           # khởi tạo Express, gắn router dưới /it4788
    ├── response.js        # send(res, status, code, message, data)
    └── routes/            # mỗi file = một nhóm API trong tài liệu
        ├── user.js        # Nhóm 1 + 2      (BE1)
        ├── group.js       # Nhóm 3          (BE1)
        ├── admin.js       # Nhóm 4 + 5      (BE1)
        ├── shopping.js    # Nhóm 8          (BE1)
        ├── food.js        # Nhóm 6          (BE2)
        ├── fridge.js      # Nhóm 7          (BE2)
        ├── meal.js        # Nhóm 9          (BE2)
        └── recipe.js      # Nhóm 10         (BE2)
```

Đã có đủ 49 route; API nào chưa làm thì trả về `501 Chưa cài đặt`. Mỗi người chỉ sửa file của nhóm API mình. Khi cần thì thêm `prisma/` (T02.4), `src/middlewares/` (T02.5), `src/supabase.js` (T03.1), `src/fcm.js` + `src/jobs/` (T05.2).

Kế hoạch deploy app Flutter + server: xem [deploy.md](deploy.md).
