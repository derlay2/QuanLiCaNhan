# Quan Ly Ca Nhan

Ung dung Flutter giup ghi lai cong viec, theo doi deadline, quan ly chi tieu,
lap ke hoach suc khoe va nhan thong bao nhac han. Du lieu luu tren may (Hive,
ma hoa AES-256) va dong bo qua Firebase khi dang nhap.

## Tinh nang

- Tao, sua, xoa va danh dau cong viec da hoan thanh; cong viec co checklist,
  tep dinh kem va lich su chinh sua.
- Gan deadline theo ngay va gio; xem deadline tren lich thang.
- Loc theo trang thai va tinh trang deadline; sap xep theo deadline, uu tien hoac
  thoi gian tao.
- Nhap cong viec bang giong noi, bang lenh nhanh tren man hinh chinh, hoac tu
  anh chup va tep lich `.ics` / bang tinh `.xlsx`.
- Quan ly chi tieu theo thang co ngan sach.
- Ke hoach the duc va suc khoe (cao, nang, muc tieu) tao lich tap tren may.
- Tro ly chay tren may: cau hoi va du lieu cong viec khong gui len may chu. Model
  ngon ngu duoc tai ve mot lan khi can (can mang lan dau).
- Tu hoc tren may tu lan nguoi dung sua: cach noi voi tro ly, danh muc, khung gio
  quen. Xem va xoa o Cai dat > "App da hoc gi ve ban".
- The "Hom nay" o trang chinh gom viec con lai, so tien con nen chi, buoi tap va
  viec de tre nhat.
- Xong viec co ton tien thi hoi ghi khoan chi, doan so tien tu cac lan truoc.
  Khoan tra hang thang duoc de nghi tao viec nhac. App khong tu ghi khoan nao.
- Luu title/snippet tu thong bao Gmail tren Android va xem digest 7 ngay tren may.
- Len lich thong bao va bao thuc cho cong viec quan trong (Android).

## Yeu cau

- Flutter 3.47 hoac moi hon, kem Dart SDK theo `environment.sdk` trong `pubspec.yaml`
  (hien tai `^3.12.0`).
- Android Studio va Android SDK neu chay tren Android; JDK 17 de Gradle build.
- Xcode neu build cho iOS/macOS.
- Mot project Firebase (Auth, Firestore, Storage).

## Cau hinh

1. Tao project Firebase, bat Authentication (Email/Password va Google), Firestore
   va Storage. Dat file cau hinh Android `android/app/google-services.json`. File
   nay duoc git bo qua, khong commit.
2. Trien khai rules:

   ```bash
   firebase deploy --only firestore:rules,storage
   ```

   `firestore.rules` chi cho moi nguoi dung doc/ghi `users/{uid}/tasks` va
   `users/{uid}/expenses`. `storage.rules` gioi han tep trong thu muc theo UID va
   toi da 25 MiB moi tep.
3. Sao chep `.env.example` thanh `.env` va dien gia tri that. Cac bien
   `FIREBASE_*` va `GOOGLE_SERVER_CLIENT_ID` duoc truyen vao luc build qua
   `--dart-define`. Script `scripts/run_with_env.ps1` doc `.env` va chay app
   (Windows PowerShell).

## Chay ung dung

```bash
flutter pub get
flutter run
```

Voi Windows PowerShell va file `.env`:

```powershell
.\scripts\run_with_env.ps1 -d <device-id>
```

Xem thiet bi dang ket noi: `flutter devices`.

## Kiem tra

```bash
flutter analyze
flutter test
```

222 ca thu tren may ao Android (kho ma hoa va giao dien that):

```bash
flutter test integration_test/life_links_device_test.dart -d emulator-5554
```

6 ca hoan tac tren may ao (nhac han, tep dinh kem, giao dien):

```bash
flutter test integration_test/undo_device_test.dart -d emulator-5554
```

Kiem tra Firestore Rules va Storage Rules tren emulator (can Java 21, Node va
Firebase CLI, khong dung toi Firebase that):

```bash
npm install --prefix tool/firestore_rules_test
firebase emulators:exec --only firestore,storage --project demo-rules-check "npm run check --prefix tool/firestore_rules_test"
```

CI (GitHub Actions, `.github/workflows/flutter.yml`) chay cac lenh tren moi
push va pull request.

## Tai va cai dat APK

Ban APK da ky san cho Android nam o trang phat hanh tren GitHub:

- Trang phat hanh: https://github.com/derlay2/QuanLiCaNhan/releases
- Tai file `QuanLiCaNhan-<phien-ban>.apk` (vi du `QuanLiCaNhan-v1.0.0.apk`) o
  muc Assets cua ban phat hanh moi nhat.

Cai dat tren Android:

1. Mo file APK vua tai. Neu may hoi, cho phep cai dat tu nguon nay (Cai dat >
   Ung dung > Truy cap dac biet > Cai dat ung dung khong xac dinh).
2. Chon Cai dat.

Cap nhat len ban cu: APK duoc ky bang cung mot khoa phat hanh nen cai de len ban
cu, du lieu tren may duoc giu nguyen.

## Phat hanh Android

Tao khoa phat hanh (chi lam mot lan, giu an toan):

```bash
keytool -genkey -v -keystore android/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Tao `android/key.properties` (file nay duoc git bo qua):

```properties
storePassword=...
keyPassword=...
keyAlias=upload
storeFile=../upload-keystore.jks
```

Khi thieu `key.properties`, ban release van build duoc nhung ky bang khoa debug
va Gradle in canh bao. Khong phat hanh ban nhu vay.

```bash
flutter build appbundle --release
```

### Ban APK khong doc thong bao

Play Protect co the chan APK tai ngoai CH Play neu app xin quyen doc thong bao.
Script sau tao ban khong co quyen nay va an muc Gmail (can `.env` va
`android/key.properties`):

```powershell
.\scripts\build_apk_no_notification.ps1
```

### Phat hanh APK len GitHub Release

Workflow `.github/workflows/release.yml` tu build APK da ky va tao GitHub Release
khi day mot tag dang `v*`:

```bash
git tag v1.0.0
git push origin v1.0.0
```

Ban phat hanh khong co quyen doc thong bao (an muc Gmail).

Workflow can 6 secret trong Settings > Secrets and variables > Actions:
`ANDROID_KEYSTORE_BASE64` (noi dung file `.jks` ma hoa base64),
`ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS`,
`DOTENV_BASE64` (noi dung `.env` ma hoa base64), va
`GOOGLE_SERVICES_JSON_BASE64` (noi dung `android/app/google-services.json` ma hoa
base64). Giu file `.jks` va mat khau o noi an toan, mat chung thi khong cap nhat
duoc ban cho nguoi da cai.

## Bao mat va quyen rieng tu

- Hive (cong viec, chi tieu, cai dat, ho so suc khoe, phan hoi goi y) duoc ma
  hoa AES-256. Khoa nam trong Android Keystore, qua `flutter_secure_storage`.
  Box plaintext cu duoc chuyen sang ban ma hoa va xoa file cu o lan mo dau tien.
- Thong bao da quet duoc ma hoa AES-256-GCM. Tep dinh kem, bo nho dem Firestore
  va tep sao luu `.json` khong duoc ung dung ma hoa.
- File Hive va khoa **khong** nam trong ban sao luu Android
  (`res/xml/data_extraction_rules.xml`). Du lieu duoc khoi phuc tu Firestore khi
  dang nhap lai.
- Dang xuat: neu moi thay doi da duoc dong bo, cong viec va chi tieu cua tai
  khoan do bi xoa khoi may. Neu con thay doi chua gui len, du lieu duoc giu lai
  va se dong bo khi dang nhap lai.
- Khong dung HTTP thuong (`usesCleartextTraffic="false"`).
- Loi cua he thong thong bao duoc ghi log, khong lam hong thao tac luu cong viec.

## Quyen Android

| Quyen | Ly do |
|---|---|
| `POST_NOTIFICATIONS` | Hien thong bao nhac viec |
| `SCHEDULE_EXACT_ALARM`, `USE_EXACT_ALARM` | Bao thuc dung gio |
| `USE_FULL_SCREEN_INTENT` | Hien man hinh bao thuc khi dang khoa |
| `RECORD_AUDIO` | Nhap cong viec bang giong noi |
| `RECEIVE_BOOT_COMPLETED` | Dat lai nhac viec sau khi khoi dong lai may |
| `FOREGROUND_SERVICE*`, `WAKE_LOCK`, `VIBRATE` | Phat chuong bao thuc |
| `BIND_NOTIFICATION_LISTENER_SERVICE` | Quet thanh thong bao khi nguoi dung bam nut (nguoi dung cap quyen trong Settings) |

## Thong bao Gmail tren Android

Mo panel Gmail tren man hinh chinh va cap quyen **Notification access** trong
Android Settings. App chi doc khi bam nut quet: lay moi thong bao dang hien, cua tat ca app,
bo qua tin co ma OTP, ma hoa khi luu, luu toi da 30 ngay, va tao
digest 7 ngay tu title/snippet tren thiet bi. Khong can Gmail OAuth. Gmail can
bat hien noi dung xem truoc de snippet co trong thong bao. iOS khong cho phep doc
thong bao cua app khac.

## Backend nhan dang giong noi (tuy chon)

Thu muc `backend/` la API FastAPI dung PhoWhisper de phien am tieng Viet. **Hien
tai app Flutter chua goi API nay**; nhan dang giong noi tren may dung
`speech_to_text`. Chi cau hinh backend khi can thu nghiem PhoWhisper. Xem
[backend/README.md](backend/README.md).

## Icon ung dung

Icon nguon nam tai `Pic/Icon.png`. Sau khi thay icon, chay:

```bash
dart run flutter_launcher_icons
```

## Cau truc chinh

- `lib/main.dart`: khoi tao Firebase, Hive, thong bao va chuyen nguoi dung.
- `lib/screens`: cac man hinh. `home_screen.dart` la man hinh chinh.
- `lib/widgets`: widget dung chung; `lib/widgets/home` la cac widget cua man hinh chinh.
- `lib/models`: model du lieu (Hive adapter sinh ra bang `build_runner`).
- `lib/database`: kho Hive cuc bo (`local_db.dart`, `expense_db.dart`) va
  `secure_boxes.dart` (ma hoa).
- `lib/services`: dong bo Firestore, thong bao, bao thuc, Gmail, giong noi.
- `lib/ai`: goi y, tro ly, du doan tre han va ke hoach suc khoe (chay tren may).
- `ml`: huan luyen mang no-ron hieu cau tieng Viet, xem `ml/README.md`.
- `lib/utils`: parser, bo loc, dinh dang, import/export.
- `test`: unit test va widget test.
- `tool/spike`: ban thu nghiem LLM va TTS, khong thuoc ban app chinh.
  Chay: `flutter run -t tool/spike/llm_spike_main.dart`.
