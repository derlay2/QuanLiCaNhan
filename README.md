# Quan Ly Ca Nhan

Ung dung Flutter giup ghi lai cong viec, theo doi deadline va nhan thong bao nhac han.

## Tinh nang

- Tao, sua, xoa va danh dau cong viec da hoan thanh.
- Gan deadline theo ngay va gio.
- Xem deadline tren lich thang, co dau danh ngay co cong viec.
- Loc cong viec theo trang thai va tinh trang deadline.
- Sap xep theo deadline, uu tien hoac thoi gian tao.
- Nhap cong viec bang giong noi khi thiet bi ho tro.
- Them, doi lich hoac huy cong viec bang lenh nhanh tren man hinh chinh.
- Luu title/snippet tu thong bao Gmail tren Android va xem digest 7 ngay tren may.
- Luu du lieu cuc bo bang Hive.
- Dong bo tep dinh kem qua Firebase Storage khi dang nhap; tep duoc cache tren
- tung thiet bi de van mo duoc khi offline.
- Len lich thong bao nhac han tren Android.

## Lenh nhanh

O lenh tren man hinh chinh ho tro cac mau sau; app luon hien xem truoc va yeu
cau xac nhan truoc khi thay doi du lieu:

```text
Them nop bao cao thu 3 luc 10 gio
Doi hop nhom tu thu 3 sang thu 5 luc 9 gio
Huy hop nhom
```

Lenh doi/huy can ten cong viec dang mo de tim. Neu trung nhieu cong viec, app
se cho chon truoc khi hien xac nhan.

## Dong bo tep dinh kem

Bat Firebase Storage cho project, sau do trien khai rules:

```bash
firebase deploy --only storage
```

Rules gioi han doc/ghi tep trong thu muc theo UID tai khoan va kich thuoc moi tep
toi da 25 MiB. Tep da gan truoc khi dang nhap van o tren may; dang nhap va sua
task (hoac gan lai tep) de day chung len Storage.

## Thong bao Gmail tren Android

Mo panel Gmail tren man hinh chinh va cap quyen **Notification access** trong
Android Settings. App chi luu thong bao tu package Gmail, toi da 30 ngay, va
tao digest 7 ngay tu title/snippet tren thiet bi; khong can Gmail OAuth, Resend
hay Render cho tinh nang nay. Android cap quyen nay o muc notification listener
he thong, nen app hien ro pham vi va chi xu ly package Gmail. Gmail can bat hien
noi dung xem truoc de snippet co trong notification. iOS khong cho phep doc
notification cua app khac.

## Yeu cau

- Flutter 3.38.1 hoac moi hon.
- Dart SDK 3.10.0 hoac moi hon.
- Android Studio va Android SDK neu chay tren Android.
- Xcode neu build cho iOS/macOS.

## Chay ung dung

```bash
flutter pub get
flutter run
```

Xem thiet bi dang ket noi:

```bash
flutter devices
```

Chay tren Android emulator cu the:

```bash
flutter run -d emulator-5554
```

## Kiem tra

```bash
flutter analyze
flutter test
```

## Icon ung dung

Icon nguon nam tai `Pic/Icon.png`. Sau khi thay icon nguon, chay lenh sau de sinh lai icon cho cac nen tang:

```bash
dart run flutter_launcher_icons
```

## Cau truc chinh

- `lib/screens`: cac man hinh cua ung dung.
- `lib/models`: model du lieu cong viec.
- `lib/database`: luu tru du lieu cuc bo.
- `lib/services`: thong bao va nhap giong noi.
- `lib/widgets`: cac widget tai su dung.
- `test`: unit test va widget test.
