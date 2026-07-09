# NIIMBOT Label Printer (Flutter Android)

แอป Flutter Android สำหรับค้นหา เชื่อมต่อ และสั่งพิมพ์ฉลากไปยังเครื่องพิมพ์ NIIMBOT
ผ่าน Bluetooth BLE โดยใช้ package [`niim_blue_flutter`](https://pub.dev/packages/niim_blue_flutter)

## ⚠️ สิ่งสำคัญที่ต้องตรวจสอบก่อนใช้งานจริง (B31)

`niim_blue_flutter` ระบุว่ารองรับ B1, B21, D110, D11 อย่างเป็นทางการ และ "auto-detect
85+ models" แต่ **ไม่ได้ยืนยันรุ่น B31 อย่างชัดเจน** ในเอกสาร ณ วันที่เขียนโปรเจกต์นี้
โค้ดถูกออกแบบให้ B31 *น่าจะ*ทำงานได้ผ่านการ auto-detect ของ `createPrintTask()`
แต่คุณต้องทดสอบกับเครื่องจริงก่อน — ดูจุดที่มี `TODO(verify-B31)` ใน
`lib/services/printer_service.dart`

หากเครื่องพิมพ์ตรวจไม่พบ (`createPrintTask()` คืนค่า `null`) แอปจะโยน
`PrinterNotDetectedException` พร้อมข้อความแจ้งเตือนที่หน้า Print

## โครงสร้างโปรเจกต์

```
lib/
├── main.dart
├── screens/
│   ├── home_screen.dart          # ค้นหา/เชื่อมต่อเครื่องพิมพ์
│   └── label_editor_screen.dart  # ออกแบบฉลาก + preview + print
├── services/
│   └── printer_service.dart      # ChangeNotifier + PrinterAdapter (BLE logic)
├── models/
│   ├── printer_device.dart
│   └── label_data.dart
├── widgets/
│   ├── printer_list_item.dart
│   └── label_preview.dart
└── utils/
    └── permission_helper.dart
```

`printer_service.dart` แยก logic ออกเป็น 2 ชั้น:
- **`PrinterAdapter`** (abstract) — สัญญา (interface) ที่ไม่ผูกกับ package ใดๆ
- **`NiimBlueAdapter`** — implementation จริงที่เรียก `niim_blue_flutter`

ถ้าต้องเปลี่ยนไปใช้ package NIIMBOT ตัวอื่น (เช่น `niimbot_print`,
`niimbot_label_printer`) ให้เขียน adapter class ใหม่ implement `PrinterAdapter`
แล้วเปลี่ยนบรรทันเดียวใน `PrinterService(adapter: ...)` — ไม่ต้องแก้ UI เลย

## วิธี Run

โปรเจกต์นี้ให้เฉพาะโค้ด Dart/lib + `pubspec.yaml` + `AndroidManifest.xml`
(ไม่รวมโฟลเดอร์ platform เต็มรูปแบบที่ Flutter generate ให้อัตโนมัติ) ให้ทำตามนี้:

```bash
# 1. สร้างโครงโปรเจกต์ Flutter เปล่าในโฟลเดอร์ใหม่ (จะได้ android/, ios/ ฯลฯ)
flutter create --platforms=android --org com.yourcompany niimbot_label_app
cd niimbot_label_app

# 2. คัดลอกไฟล์จากโปรเจกต์นี้ทับเข้าไป
#    - pubspec.yaml
#    - android/app/src/main/AndroidManifest.xml
#    - lib/ (ทั้งโฟลเดอร์ ทับของเดิม)

# 3. ตั้ง minSdkVersion >= 21 ใน android/app/build.gradle
#    (ดูรายละเอียดหัวข้อ Android Setup ด้านล่าง)

# 4. ติดตั้ง dependencies
flutter pub get

# 5. เสียบเครื่อง Android (API 29+ / Android 10+) แล้วรัน
flutter run
```

### Android Setup เพิ่มเติม

ใน `android/app/build.gradle` ตั้งค่า:

```gradle
android {
    defaultConfig {
        minSdkVersion 21   // niim_blue_flutter ต้องการอย่างน้อย 21
        targetSdkVersion 34
    }
}
```

สิทธิ์ (permissions) ถูกใส่ไว้ใน `AndroidManifest.xml` ที่แนบมาแล้ว ครอบคลุมทั้ง:
- Android ≤11: `BLUETOOTH`, `BLUETOOTH_ADMIN`, `ACCESS_FINE_LOCATION`
- Android 12+: `BLUETOOTH_SCAN` (neverForLocation), `BLUETOOTH_CONNECT`

## จุดที่อาจต้องแก้ไข (TODO markers ในโค้ด)

ค้นหาคำว่า `TODO` ในโปรเจกต์เพื่อดูจุดที่ขึ้นกับเวอร์ชัน/พฤติกรรมจริงของ
`niim_blue_flutter` ที่อาจไม่ตรงกับ README ของ package (pub.dev บางครั้งไม่ sync
กับโค้ดจริง 100%):

1. **`printer_service.dart` → `NiimBlueAdapter.scan()`**
   ชนิดข้อมูลที่ `listDevices()` คืนกลับมา (field name เช่น `name`, `id`,
   `deviceId`, `address`) อาจต่างจากที่เขียนไว้ — ปรับ mapping ให้ตรงกับ
   field จริงถ้า build error

2. **`NiimBlueAdapter.isConnected`**
   README ไม่ได้ระบุ getter นี้ชัดเจน โค้ดพยายามอ่านแบบ `dynamic` และมี
   fallback เป็น `false` — สถานะการเชื่อมต่อหลักของแอปอ้างอิงจาก
   `PrinterService._state` ที่เรา track เองอยู่แล้ว ไม่ได้พึ่ง getter นี้
   เป็นหลัก

3. **`labelType` ใน `PrintOptions`**
   ค่าที่ใช้ได้ขึ้นกับม้วนฉลาก (gap-detect / black-mark / continuous)
   ค่าเริ่มต้น `1` เป็นค่าที่ใช้ได้บ่อยที่สุด แต่ควรทดสอบกับม้วนฉลากจริงของคุณ

4. **DPI ของ B31** (`lib/models/label_data.dart` → `LabelSize.widthPx/heightPx`)
   ตั้งค่า default ไว้ที่ 203 DPI (ค่าทั่วไปของเครื่องพิมพ์ NIIMBOT ขนาดเล็ก)
   ถ้าฉลากออกมาสเกลผิด ให้ปรับค่า `dpi` ตรงนี้

5. **`PrinterNotDetectedException`**
   ถ้าเกิดข้อผิดพลาดนี้บ่อย แปลว่า `niim_blue_flutter` เวอร์ชันที่ใช้ยังไม่รู้จัก
   B31 — ให้ตรวจสอบ GitHub ของ package
   (https://github.com/kidwar/flutter-niimblue-lib) ว่ามีอัปเดตรองรับ B31
   หรือยัง หรือพิจารณาย้ายไปใช้ package ทางเลือกที่กล่าวถึงใน `pubspec.yaml`

## Dependencies หลัก

| Package | ใช้ทำอะไร |
|---|---|
| `niim_blue_flutter` | เชื่อมต่อ + สั่งพิมพ์ผ่าน BLE ไปยัง NIIMBOT |
| `provider` | State management |
| `permission_handler` | ขอสิทธิ์ Bluetooth/Location |
| `screenshot` | เผื่อกรณีต้องแปลง preview widget เป็นภาพ (ปัจจุบันการพิมพ์จริงใช้ native drawing ของ niim_blue_flutter แทน ซึ่งคมชัดกว่า) |
| `barcode_widget` | แสดง barcode บนหน้าจอ preview |
