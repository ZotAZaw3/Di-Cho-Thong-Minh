# Đánh giá backend: chạy local và kiểm thử

- Ngày kiểm thử: 08/12/2026
- Nhánh: `newfix-30/11` (commit `392edf3`)
- Phạm vi: thư mục `server/` (Node.js + Express 5 + PostgreSQL). App Flutter chỉ kiểm tra build/test cơ bản.

## 1. Tóm tắt

| Hạng mục | Kết quả |
| --- | --- |
| Chạy local theo README | Chạy được. Phải đổi cổng Postgres vì máy đã có Postgres khác ở cổng 5432 (xem mục 2) |
| Test tự động (`npm test`, có test tích hợp) | **160/160 pass** (12 file, ~41 giây) |
| Lint (`npm run lint`) | Không có lỗi, không có cảnh báo |
| Kiểm thử E2E thủ công trên server đang chạy | **101 ca: 98 đạt, 3 khác kỳ vọng.** Cả 3 ca đều là hành vi do thiết kế hoặc lỗi nhỏ, không phải lỗi chức năng (mục 4.2) |
| Kiểm thử đồng thời (race condition) | 4/5 đúng. **1 lỗi thật: `Idempotency-Key` không chống được request gửi đồng thời** (mục 5, B1) |
| Hiệu năng (1000 request mỗi API) | 290–440 req/s với API có DB, p95 < 90 ms ở 20 kết nối đồng thời, 0 lỗi |
| App Flutter | `flutter analyze` không có lỗi, `flutter test` 9/9 pass |

**Kết luận:** backend chạy được và ổn định, đủ để demo và nộp bài. Kiến trúc phân lớp rõ ràng, kiểm tra đầu vào chặt,
phân quyền theo nhóm đúng (không có lỗ hổng IDOR trong các ca đã thử), không có lỗi 500 với dữ liệu xấu. Có **1 lỗi
mức trung bình** nên sửa trước khi nộp (B1) và một số điểm nhỏ về bảo mật và tính nhất quán (mục 5).

## 2. Chạy dự án local

Làm theo `README.md` (mục "Chạy local"), cách A (Docker):

| Bước | Lệnh | Kết quả |
| --- | --- | --- |
| Công cụ | Node `v24.20.0`, npm 12, Docker 29.9, Flutter | README ghi Node 22; `package.json` yêu cầu `>=22` nên Node 24 chạy được |
| Cài thư viện | `npm install` | Thành công; npm cảnh báo 5 lỗ hổng trong thư viện (mục 5, B8) |
| Database | `docker compose --profile local up -d db` | **Lỗi**: `Bind for 0.0.0.0:5432 failed: port is already allocated` (cổng đang dùng bởi container Postgres của dự án khác trên máy) |
| Cách xử lý | `docker run -d --name dicho-db -e POSTGRES_PASSWORD=postgres -e POSTGRES_DB=dicho -p 127.0.0.1:5433:5432 postgres:16-alpine` | Chạy Postgres 16 ở cổng 5433, không sửa file compose |
| `.env` | Copy từ `.env.example`, `DATABASE_URL=postgresql://postgres:postgres@localhost:5433/dicho` | OK |
| Migrate + seed | `npm run db:setup` | Áp 3 migration; seed 11 đơn vị, 9 category, 32 thực phẩm, 5 công thức, 3 tài khoản demo |
| Server | `npm start` | `API chạy tại http://localhost:3000/it4788 (auth: local, storage: local, push: log)` |
| Health | `GET /it4788/health` | `{"code":"00000","message":"Thành công","data":{"status":"ok"}}` |

Góp ý cho README: thêm vào bảng "Lỗi hay gặp" dòng *"`port is already allocated` / cổng 5432 đã bị dùng → đổi cổng
Postgres (vd. 5433) và sửa `DATABASE_URL` theo"*. Lỗi này hay gặp với sinh viên đã cài Postgres hoặc chạy nhiều đồ án.

## 3. Test tự động

Lệnh: `TEST_DATABASE_URL=postgresql://postgres:postgres@localhost:5433/dicho_test npm test` (DB `dicho_test` riêng).

| File | Số test | Kết quả | Thời gian |
| --- | ---: | --- | ---: |
| `tests/app.test.js` | 7 | Pass | 0,2 s |
| `tests/routes.test.js` | 89 | Pass | 0,5 s |
| `tests/integration/admin.test.js` | 5 | Pass | 1,2 s |
| `tests/integration/auth.test.js` | 7 | Pass | 1,6 s |
| `tests/integration/food.test.js` | 3 | Pass | 0,9 s |
| `tests/integration/fridge.test.js` | 6 | Pass | 1,5 s |
| `tests/integration/group.test.js` | 5 | Pass | 1,4 s |
| `tests/integration/meal-recipe.test.js` | 4 | Pass | 1,0 s |
| `tests/integration/notification.test.js` | 4 | Pass | 1,1 s |
| `tests/integration/review-fixes.test.js` | 3 | Pass | 1,2 s |
| `tests/integration/shopping.test.js` | 5 | Pass | 2,2 s |
| `tests/integration/srs-features.test.js` | 22 | Pass | 7,3 s |
| **Tổng** | **160** | **160 pass** | ~41 s |

Nhận xét:

- `routes.test.js` (89 test) kiểm tra mọi route đều được khai báo và có auth/validate, chạy không cần DB.
- Test tích hợp chạy trên Postgres thật, phủ các luồng nghiệp vụ chính.
- Số test tích hợp còn mỏng so với ~66 API (64 test). Chưa có test cho request đồng thời; lỗi B1 lọt qua vì vậy.
- Chưa đo độ phủ code (chưa cài `@vitest/coverage-v8`).
- README nói "CI chạy cho mọi PR" nhưng repo này không có file cấu hình CI (`.gitlab-ci.yml` / `.github/workflows`).

## 4. Kiểm thử E2E trên server đang chạy

Script tự viết gọi HTTP vào `http://localhost:3000/it4788` theo luồng người dùng thật: đăng ký → lấy mã xác minh
trong log server → đăng nhập → tạo nhóm → thao tác tủ lạnh / mua sắm / công thức / bữa ăn → admin → đổi mật khẩu /
đăng xuất / xóa tài khoản. Có kèm các ca lỗi và ca tấn công cơ bản.

### 4.1 Kết quả theo nhóm

| Nhóm | Số ca | Đạt | Nội dung chính |
| --- | ---: | ---: | --- |
| Hệ thống | 7 | 7 | health, Swagger, openapi.json, route 404 (`00905`), JSON hỏng trả 400 đúng envelope, header helmet, rate limit (`00024`) |
| Xác thực | 15 | 15 | đăng nhập đúng/sai, thiếu trường, email sai định dạng, SQL injection, đăng ký, trùng email, mật khẩu ngắn, chưa xác minh, mã sai, xác minh, refresh |
| Phân quyền | 10 | 10 | không token / token rác / `alg=none` / dùng refresh token thay access token; user thường gọi API admin; **IDOR**: nhóm khác sửa/xóa đồ tủ lạnh, thêm task, xóa công thức đều trả 404 |
| Tài khoản | 8 | 8 | đổi mật khẩu (token cũ mất hiệu lực), đăng xuất (token mất hiệu lực), xóa tài khoản |
| Nhóm | 3 | 3 | xem nhóm, user chưa vào nhóm bị chặn, tạo nhóm |
| Thực phẩm | 7 | 7 | tìm không dấu (`thit ga` ra "Thịt gà"), SQL injection ở `?q`, tạo món riêng, trùng tên, không sửa được món chung |
| Tủ lạnh | 8 | 7 | thêm (tên không phân biệt hoa thường, số `"1,5"`), số âm, Idempotency-Key (gửi tuần tự), sửa, xem, path traversal |
| Mua sắm | 11 | 11 | tạo list, thêm task có quy đổi đơn vị, trùng món, **đã mua → tủ lạnh +2, hoàn tác → trừ lại đúng**, khóa sửa món đã mua, sao chép list |
| Công thức | 7 | 7 | tạo, **lọc XSS** (`<script>`, `onerror`, `javascript:` bị bỏ), yêu thích (gọi lại không lỗi), gợi ý món |
| Bữa ăn | 6 | 5 | thêm từ công thức, xem theo ngày, **nấu → trừ nguyên liệu**, nấu lần 2 bị chặn, khoảng ngày > 62 bị chặn |
| Thống kê, thông báo | 4 | 4 | report, `from > to`, hộp thư, đánh dấu đã đọc |
| Admin | 12 | 11 | CRUD category, trùng, xóa category đang dùng (`00910`), logs, tìm user, cấu hình + giới hạn, khóa tài khoản |
| Upload | 3 | 3 | từ chối file HTML, từ chối ảnh > 5 MB |
| **Tổng** | **101** | **98** | |

### 4.2 Ba ca khác kỳ vọng

| Ca | Kỳ vọng của script | Thực tế | Đánh giá |
| --- | --- | --- | --- |
| Gõ sai tên `"Thit gaa"` khi thêm vào tủ lạnh | 404 kèm `data.suggestions` | 404 `00194`, không có gợi ý | Gợi ý chỉ tìm theo chuỗi con (`LIKE`) nên không bắt lỗi gõ. Không phải lỗi, nhưng tính năng gợi ý yếu hơn tài liệu mô tả (B6) |
| `POST meal/` với `name: "bữa khuya"` | 400 `00316` (bữa sai) | 201, lưu thành **bữa sáng** | `name` không phải sáng/trưa/tối thì bị coi là tên món, rồi bữa mặc định là `breakfast`. Đúng như comment trong code nhưng dễ lưu sai mà không báo (B5) |
| Gọi API bằng token của tài khoản vừa bị khóa | 403 `00903` | 401 `00012` | Khóa tài khoản thu hồi luôn token, nên trả "token không hợp lệ". Hành vi an toàn; đăng nhập lại thì nhận đúng `00903`. Không phải lỗi |

### 4.3 Kiểm tra đầu vào biên

Không ca nào gây lỗi 500. Server trả mã 400 đúng cho: `quantity` = `1e308` / `"abc"`, ngày `2026-02-30`, `note` 100.000
ký tự, `itemId` = `"1 OR 1=1"` hoặc số vượt kiểu, `listId` âm, `tasks` rỗng hoặc 5000 phần tử, `limit` quá lớn,
`Idempotency-Key` 200 ký tự, nơi để không hợp lệ. Body có `__proto__` không gây ảnh hưởng.

## 5. Kiểm thử đồng thời và hiệu năng

### 5.1 Race condition (10 request giống nhau gửi cùng lúc)

| Kịch bản | Kết quả | Đánh giá |
| --- | --- | --- |
| Đánh dấu "đã mua" cùng một task 10 lần | Tủ lạnh +1 (đúng) | Đạt |
| Nấu cùng một bữa 10 lần | 1 thành công, 9 trả `00909`, trừ kho 1 lần | Đạt |
| Thêm cùng một món vào list 10 lần | 1 thành công, 9 trả `00285`, list có 1 món | Đạt |
| Đăng ký cùng một email 5 lần | 1 thành công, 4 bị từ chối | Đạt về dữ liệu; mã trả `00909` thay vì `00032` (B7) |
| `POST fridge/` 10 lần **cùng `Idempotency-Key`** | **10 lần đều 201, tủ lạnh +10** (đúng ra +1) | **Lỗi (B1)** |

### 5.2 Tải

Chạy trên instance thứ hai (cổng 3001, nới rate limit, tắt job), 1000 request mỗi API, đăng nhập bằng `demo`:

| API | Đồng thời | req/s | p50 (ms) | p95 (ms) | p99 (ms) | Lỗi |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `GET health` | 20 | 2469 | 7 | 16 | 21 | 0 |
| `GET food/` | 20 | 289 | 67 | 84 | 111 | 0 |
| `GET fridge/` | 20 | 423 | 46 | 57 | 63 | 0 |
| `GET shopping/` | 20 | 379 | 51 | 67 | 75 | 0 |
| `GET recipe/suggest/` | 20 | 316 | 62 | 75 | 82 | 0 |
| `GET report/` | 20 | 383 | 51 | 59 | 63 | 0 |
| `GET fridge/` | 50 | 442 | 112 | 123 | 130 | 0 |

Khi gọi tuần tự, `GET fridge/` mất 12 ms (p50) và 15 ms (p95). Hiệu năng dư thừa cho quy mô đồ án. Mỗi request có
đăng nhập tốn 2 câu SQL để kiểm tra token (đọc `auth_local_accounts` rồi đọc `users`); chấp nhận được.

## 6. Danh sách vấn đề

Mức độ: **Trung bình**: nên sửa trước khi nộp. **Thấp**: nên biết, sửa nếu còn thời gian.

| # | Mức | Vấn đề | Vị trí | Đề xuất |
| --- | --- | --- | --- | --- |
| B1 | Trung bình | `Idempotency-Key` không chống được request đồng thời. Code kiểm tra log trước, rồi mới thêm món, rồi mới ghi log (`ON CONFLICT DO NOTHING`); kết quả `insertLog` bị bỏ qua nên món vẫn được thêm. App gửi lại khi mạng chập chờn (đúng trường hợp header này cần xử lý) có thể thêm trùng | [fridge.service.js:37-56](../server/src/services/fridge.service.js#L37-L56) | Đầu transaction gọi `SELECT pg_advisory_xact_lock(hashtext($1 \|\| ':' \|\| $2))` theo `group.id` + key rồi mới kiểm tra; hoặc kiểm tra giá trị trả về của `insertLog`, nếu `false` thì rollback và trả về món đã có. Thêm test gửi đồng thời |
| B2 | Thấp | Refresh token không được xoay vòng: một refresh token dùng được nhiều lần trong 30 ngày (đã thử 3 lần liên tiếp, đều `00065`). Lộ refresh token thì kẻ gian lấy được access token tới khi người dùng đăng xuất hoặc đổi mật khẩu | [authLocal.js](../server/src/services/gateways/authLocal.js) (`refresh`) | Chấp nhận được với đồ án. Nếu muốn chặt: mỗi lần refresh tăng `token_version`, hoặc lưu `jti` của refresh token |
| B3 | Thấp | Đăng nhập và nhập mã xác minh chỉ được chặn bởi rate limit chung 120 request/phút/IP; không giới hạn số lần thử theo tài khoản | `user/login/`, `user/verify-email/` | Đếm số lần sai theo email (vd. 5 lần thì khóa tạm hoặc hủy mã) |
| B4 | Thấp | Khi `AUTH_DRIVER=local` và không đặt `NODE_ENV=production`, server dùng JWT secret mặc định ghi trong code. Dockerfile có đặt `NODE_ENV=production` nên an toàn khi chạy Docker; chạy `npm start` thẳng trên VPS thì ai biết secret này cũng giả được token | [env.js](../server/src/config/env.js) (`jwtSecret`) | Ghi cảnh báo khi khởi động nếu đang dùng secret mặc định, hoặc bắt buộc `JWT_SECRET` khi không phải `test` |
| B5 | Thấp | `POST meal/`: bữa không hợp lệ (vd. `"bữa khuya"`) không báo lỗi mà lưu thành bữa sáng | [meal.schema.js:6-22](../server/src/models/meal.schema.js#L6-L22) | Khi đã có `mealName`/`foodName`/`recipeId` mà `name` không phải từ chỉ bữa thì trả `00316` |
| B6 | Thấp | Gợi ý tên thực phẩm khi gõ sai chỉ khớp chuỗi con, không bắt lỗi gõ (`"Thit gaa"` không ra gì) | [catalog.repository.js:128](../server/src/repositories/catalog.repository.js#L128) | Dùng `pg_trgm` (`similarity()`), hoặc sửa tài liệu cho đúng hành vi |
| B7 | Thấp | Đăng ký đồng thời cùng email: request thua trả `00909` (CONFLICT chung) thay vì `00032` (email đã đăng ký) | `errorHandler` / `auth.service` | Map lỗi unique của bảng tài khoản sang `EMAIL_EXISTS` |
| B8 | Thấp | `npm audit`: 5 lỗ hổng. Chỉ 1 nằm trong dependency production: `websocket-driver` (high), do `firebase-admin` kéo vào, chỉ dùng khi `PUSH_DRIVER=fcm`. Còn lại (`cross-spawn` critical, `minimatch`) thuộc ESLint, chỉ dùng khi phát triển | `package-lock.json` | `npm audit fix` rồi chạy lại test |
| B9 | Thấp | Upload chỉ kiểm tra MIME type do client khai, không kiểm tra nội dung file (file text khai `image/png` vẫn được nhận). File lưu với đuôi theo MIME (`.png`) và tên UUID nên rủi ro thấp | [upload.js](../server/src/middlewares/upload.js) | Kiểm tra magic bytes (thư viện `file-type`) nếu muốn chặt |
| B10 | Thấp | Rate limit 120 request/phút/IP áp chung mọi API. Script E2E chạy ~3 giây đã chạm giới hạn; nhiều thiết bị dùng chung một IP (cùng Wi-Fi gia đình, NAT trường học) có thể bị chặn nhầm | [rateLimit.js](../server/src/middlewares/rateLimit.js) | Giới hạn chặt riêng cho login/đăng ký/xác minh; nới rộng cho các API đọc đã đăng nhập (hoặc đếm theo user) |
| B11 | Rất thấp | Một số thông báo lỗi lẫn tiếng Anh mặc định của zod (`Too big: expected string to have <=160 characters`); `tasks` 5000 phần tử báo "phải là mảng" trong khi lỗi thật là quá dài | `models/*.schema.js` | Đặt message tiếng Việt cho `max`; sửa message của `tasks` |

## 7. Điểm mạnh

- **Kiến trúc rõ ràng**: route → middleware (rate limit, log, auth, group guard, validate) → controller → service →
  repository. Câu SQL nằm trong repository và đều dùng tham số `$1`; thử SQL injection ở login, `?q`, `itemId` đều
  không có tác dụng.
- **Phân quyền theo nhóm chặt**: mọi truy vấn lọc theo `group_id`; truy cập dữ liệu nhóm khác trả 404 (không lộ dữ
  liệu đó có tồn tại hay không).
- **Phiên đăng nhập**: đăng xuất, đổi mật khẩu, khóa tài khoản đều thu hồi token ngay (`token_version`); `alg=none` và
  dùng refresh token thay access token đều bị chặn; mật khẩu băm bằng scrypt, so sánh `timingSafeEqual`.
- **Validate đầu vào kỹ** (zod): không lỗi 500 nào trong mọi ca biên đã thử. Envelope `{code, message, data}` nhất quán,
  mã response bám đúng bảng mã của môn.
- **Nghiệp vụ kho đúng**: mua → cộng kho, hoàn tác → trừ đúng, nấu → trừ nguyên liệu, khóa hàng (`FOR UPDATE`) nên
  đánh dấu đã mua / nấu đồng thời không bị cộng/trừ đôi.
- **Lọc XSS** trong nội dung công thức (sanitize-html); helmet, ẩn `X-Powered-By`, giới hạn body 1 MB, ảnh 5 MB.
- **Tài liệu tốt**: README hướng dẫn từng bước, `docs/api.md`, Swagger UI và Postman sinh từ code.
- **Hiệu năng** dư cho quy mô đồ án (~300–450 req/s, p95 < 90 ms).

## 8. Đề xuất ưu tiên

1. Sửa **B1** (Idempotency-Key) và thêm test gửi đồng thời cho `POST fridge/`.
2. Thêm file CI (lint + test với service Postgres) cho đúng với mô tả trong README.
3. `npm audit fix` (B8), thêm dòng lỗi "cổng 5432 đã bị dùng" vào README.
4. Nếu còn thời gian: B5 (báo lỗi bữa sai), B10 (rate limit riêng cho đăng nhập), B3, B2.

## Phụ lục: tái hiện

```bash
# Postgres cổng 5433 (nếu 5432 đã bị dùng)
docker run -d --name dicho-db -e POSTGRES_PASSWORD=postgres -e POSTGRES_DB=dicho -p 127.0.0.1:5433:5432 postgres:16-alpine
docker exec dicho-db psql -U postgres -c "CREATE DATABASE dicho_test"

cd server
# .env: DATABASE_URL=postgresql://postgres:postgres@localhost:5433/dicho
npm install && npm run db:setup && npm start
TEST_DATABASE_URL=postgresql://postgres:postgres@localhost:5433/dicho_test npm test
npm run lint

# Tái hiện B1 (cần token demo trong $TOKEN): gửi 10 request cùng lúc, tủ lạnh tăng 10 thay vì 1
for i in $(seq 10); do
  curl -s -X POST localhost:3000/it4788/fridge/ -H "Authorization: Bearer $TOKEN" \
    -H "Content-Type: application/json" -H "Idempotency-Key: same-key-1" \
    -d '{"foodName":"Cà rốt","quantity":1}' &
done; wait
```
