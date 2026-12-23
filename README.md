# RFID Reader (Flutter + Zebra RFIDAPI3 SDK 2.0.5.297)

App Android đọc thẻ RFID bằng Zebra RFID SDK, hiển thị thẻ lên màn hình và **POST JSON** tới ứng dụng bên ngoài qua Wi-Fi (IP/cổng/path cấu hình ngay trong app).

## 1. Dựng project (làm 1 lần)

```bash
flutter create --org com.example --platforms android rfid_reader_app
cd rfid_reader_app
# Giải nén file zip này ĐÈ vào thư mục rfid_reader_app (ghi đè lib/main.dart)
flutter pub add http shared_preferences permission_handler
python patch_android.py        # sửa gradle, manifest, thêm Kotlin + file AAR Zebra
flutter run                    # hoặc: flutter build apk --release
```

Đặt tên project khác cũng được: script tự đọc package từ MainActivity.kt.
Máy Android cần **Android 11+ (API 30)**, theo các app mẫu của Zebra.

## 2. Cách dùng

1. Mở **Cài đặt**:
   - **Reader cầm tay / sled** (RFD40, RFD8500, thiết bị Zebra có RFID gắn trong...): ghép Bluetooth (hoặc cắm sled) trước, app tự dò Serial, Bluetooth, USB.
   - **Reader mạng (IP)**: nhập IP reader cố định (dòng FX), chọn LLRP (5084) hoặc ZIOTC (443 + mật khẩu).
   - Nhập **IP/cổng/path** của ứng dụng nhận. Bấm *Gửi thử* để kiểm tra đường truyền.
2. Màn hình chính: **Kết nối reader**, sau đó chọn chế độ trong dropdown **Tài xế vào cổng** hoặc **Operator ID**, rồi bấm **Bắt đầu quét** (hoặc giữ cò trên reader cầm tay).
   - Chế độ tài xế gửi đúng payload thẻ hiện có.
   - Chế độ Operator thêm `"isOperator": "1"` vào payload.
3. Thẻ đọc được hiện ở khung "Thẻ vừa đọc" và trong danh sách; tự gửi API nếu bật *Tự động gửi*. Dòng gửi lỗi bấm vào để gửi lại.

## 3. API app bên ngoài cần cung cấp

`POST http://<ip>:<port><path>` với `Content-Type: application/json`, trả HTTP 2xx là thành công:

```json
{
  "epc": "E2801160600002054F4A0B3C",
  "rssi": -52,
  "antenna": 1,
  "timestamp": "2026-12-19T10:00:00.000",
  "deviceId": "android-rfid-01",
  "reader": "RFD4031-G10B700-US",
  "isOperator": "1"
}
```

- Nếu nhập API key, app gửi thêm header `X-API-Key`.
- Bản tin thử có `"test": true` và `"epc": "TEST"`.
- `epc` là mã định danh của thẻ (EPC Gen2). Cùng 1 thẻ nằm trong vùng đọc chỉ gửi 1 lần trong khoảng *chống gửi trùng* (mặc định 3 giây).
- Chạy thử không cần app thật: `python mock_server.py` (cổng 8000), rồi trỏ app tới IP máy tính.

## 4. Cấu trúc

```
lib/                      Giao diện + logic Dart
  models/                 AppSettings, TagRead
  services/               rfid_service (channel), api_client (HTTP), scan_controller, settings_store
  screens/                home_screen, settings_screen
android_overlay/          được patch_android.py chép vào android/
  kotlin/RfidManager.kt   bọc Zebra SDK (connect, inventory, sự kiện thẻ, cò)
  kotlin/MainActivity.kt  MethodChannel "rfid/methods" + EventChannel "rfid/events"
  libs/*.aar              Zebra RFIDAPI3 SDK 2.0.5.297 (bản có ZIOTC + LLRP)
```

## 5. Xử lý sự cố

| Triệu chứng | Hướng xử lý |
|---|---|
| "Không thấy reader RFID nào" | Ghép Bluetooth reader trong Cài đặt Android trước; cấp quyền Bluetooth/Vị trí cho app |
| Gửi API báo `Connection refused` / timeout | Điện thoại và máy nhận phải cùng Wi-Fi; kiểm tra firewall máy nhận; đúng cổng |
| Reader báo chưa cấu hình vùng tần số | App tự chọn vùng đầu tiên reader hỗ trợ; cần vùng khác thì đặt bằng công cụ của Zebra |
| Build release lỗi thiếu class | AAR đã kèm luật ProGuard; nếu vẫn lỗi thử `flutter build apk --release --no-shrink` |
| Đọc nhầm thẻ xung quanh | Giảm *Công suất phát* trong Cài đặt |
