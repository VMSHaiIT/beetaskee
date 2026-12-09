# Taskee Agent – App Flutter mô hình Agent & Tasker (kiểu bTaskee)

App đối tác gồm 3 vai trò trên cùng một ứng dụng:

| Vai trò | Làm gì |
|---|---|
| **Admin** (bTaskee) | Duyệt / từ chối / khóa **Agent**, cấu hình % phí nền tảng và % hoa hồng Agent |
| **Agent** (đại lý) | Đăng ký → chờ Admin duyệt → nhận **mã tuyển dụng** (VD `AGK7M2QX`). Duyệt hồ sơ Tasker, tạo việc, giao việc, xem hoa hồng |
| **Tasker** (nhân viên) | Đăng ký bằng mã Agent + CCCD + ảnh chân dung + dịch vụ → chờ Agent duyệt. Nhận việc, bắt đầu, hoàn thành, xem thu nhập |

## Luồng nghiệp vụ

```
Agent đăng ký ──► Admin duyệt ──► mã Agent được kích hoạt
                                        │
Tasker nhập mã Agent ──► gửi hồ sơ ──► Agent duyệt ──► Tasker hoạt động
                                                            │
Agent tạo việc (open) ──► Tasker nhận / Agent giao (assigned)
      ──► Tasker bắt đầu (inProgress) ──► Tasker hoàn thành (completed)
      ──► Cloud Function chia tiền:
            Tasker  = giá × (1 − phí nền tảng − hoa hồng Agent)
            Agent   = giá × hoa hồng Agent
```

## Cấu trúc

```
lib/
  main.dart                 AuthGate: điều hướng theo vai trò & trạng thái duyệt
  theme.dart                Màu cam bTaskee
  models/                   AppUser, Job, WalletTx
  services/                 AuthService, Repository (Firestore), Session, Storage
  screens/auth/             Đăng nhập, đăng ký Agent (3 bước), đăng ký Tasker (3 bước), màn chờ duyệt
  screens/agent/            Tổng quan, Nhân viên, Hồ sơ Tasker, Công việc, Tạo việc, Giao việc
  screens/tasker/           Việc mới, Lịch làm, Chi tiết việc
  screens/admin/            Duyệt Agent, cấu hình hoa hồng
  screens/common/           Thu nhập/ví, Tài khoản
firestore.rules             Phân quyền chặt theo vai trò
firestore.indexes.json      Index cần cho các truy vấn
storage.rules               Ảnh CCCD (≤ 5MB)
functions/index.js          onJobCompleted – chia tiền, cộng ví
```

## Cài đặt

Triển khai Flutter Web bằng GitHub Actions và IIS theo [hướng dẫn deploy](deploy/README.md).

Yêu cầu theo lockfile: Flutter ≥ 3.47. CI đã được kiểm tra với Flutter 3.50.0. Cần Node 20 và Firebase CLI khi triển khai Cloud Functions.

```bash
# 1. Sinh các thư mục android/ios (repo chỉ chứa lib + cấu hình)
flutter create . --org vn.logisticssoftware --project-name taskee_agent
flutter pub get

# 2. Kết nối Firebase (tạo project trên console trước)
dart pub global activate flutterfire_cli
flutterfire configure            # ghi đè lib/firebase_options.dart

# 3. Bật trên Firebase Console: Authentication (Email/Password), Firestore, Storage

# 4. Deploy rules, index, function (function cần gói Blaze)
firebase use <project-id>
cd functions && npm install && cd ..
firebase deploy --only firestore,storage,functions

# 5. Chạy
flutter run
```

### Quyền camera / thư viện ảnh (image_picker)

- **Android**: `android/app/build.gradle` → `minSdk 23`.
- **iOS** `ios/Runner/Info.plist`:
  ```xml
  <key>NSCameraUsageDescription</key><string>Chụp CCCD và ảnh chân dung</string>
  <key>NSPhotoLibraryUsageDescription</key><string>Chọn ảnh CCCD</string>
  ```

### Tạo tài khoản Admin đầu tiên

1. Đăng ký một tài khoản Agent bất kỳ trong app.
2. Firestore Console → `users/{uid}` → sửa `role = "admin"`, `status = "approved"`.
3. Tạo `settings/commission`: `{ platformRate: 0.2, agentRate: 0.1 }` (hoặc chỉnh trong tab Hoa hồng của Admin).

## Dữ liệu Firestore

| Collection | Nội dung chính |
|---|---|
| `users/{uid}` | role, status, fullName, phone, idNumber, ảnh CCCD, services, agentCode (Agent), agentId/agentName (Tasker), balance, rating, completedJobs |
| `agentCodes/{code}` | agentId, agentName, active |
| `jobs/{id}` | agentId, service, khách hàng, địa chỉ, scheduledAt, durationHours, price, status, taskerId |
| `transactions/{id}` | userId, type (`job_income` / `agent_commission`), amount, jobId — chỉ Cloud Function được ghi |
| `settings/commission` | platformRate, agentRate |

## Hướng mở rộng

- Đăng nhập bằng SĐT + OTP (Firebase Phone Auth) như bTaskee.
- Tách thông tin liên hệ khách hàng sang sub-collection chỉ Tasker đã nhận việc đọc được.
- Push notification (FCM) khi có việc mới / hồ sơ được duyệt.
- Rút tiền, đánh giá Tasker sau mỗi việc, bản đồ vị trí việc.
