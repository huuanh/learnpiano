# Mây Piano cho Android

Bản thử nghiệm 0.9.8-android.6 chạy từ Android 8.0 (API 26). APK dùng khóa debug, hỗ trợ arm64-v8a, armeabi-v7a và x86_64. Ứng dụng hoạt động ngoại tuyến.

## Chơi đàn

- Chạm phím hoặc cắm đàn MIDI qua cổng USB hỗ trợ chế độ host. Khi Android cung cấp thiết bị MIDI, tên thiết bị xuất hiện phía trên. Ứng dụng dùng cổng ra đầu tiên của đàn và ưu tiên GX61.
- Chọn **Thư viện** để tìm 91 bản tập, 8 bài luyện ngón và 69 bài trong danh sách **Piano thầy Minh**. Có thể gõ tên không dấu.
- Khi xoay ngang, đàn và trang **Toàn bản** tự ẩn thanh hệ thống. Vuốt xuống từ mép trên để hiện lại. Các nút điều khiển nằm chung một hàng phía trên khi màn hình đủ rộng. Xoay dọc để trở về bố cục hai hàng.
- Trong bài tập, hai khuông hiện mặc định. Chọn **Thẻ nốt** hoặc **Khuông** để chuyển chế độ. **Toàn bản** mở trang nhạc cuộn được, có nút đổi cỡ, nút ▶/⏸ bên trái thanh tua và ô BPM bên phải. Khi chuyển qua lại giữa hai màn hình, bài tiếp tục phát hoặc giữ nguyên vị trí tạm dừng. Khi dừng nghe, chạm vào nốt để chuyển đến bước tập tương ứng của tay đã chọn.
- Chọn **Tay trái** hoặc **Tay phải** để Mây đệm tay kia. Chọn **Trợ tập** để chỉnh tốc độ, âm lượng đệm và lặp cả bài. Thẻ nốt hiển thị số ngón, phím cam chỉ tay trái, xanh chỉ tay phải.
- **Trợ tập → Kết quả từng tay** hiển thị điểm nốt, điểm nhịp, số nốt thừa, sớm và muộn. Mỗi bước chỉ tính lần thử đầu. Sau khi chơi hết bài, kết quả được giữ đến khi bắt đầu lượt tiếp theo.
- Chạm **▶** bên trái thanh tua để nghe từ bước hiện tại. Nút này chuyển thành **⏸** khi đang phát. Kéo thanh tua rồi thả để nghe tiếp từ bước vừa chọn. Nếu bài đang tạm dừng, chạm **▶** hoặc nhấn phím cách để phát tiếp. Bấm **■** để trở về bước đang tập.
- Chạm số **BPM** bên phải thanh tua của bài, nhập tempo từ 20 đến 300 rồi nhấn **Enter** hoặc **Xong**. Tempo nghe thử được lưu riêng cho từng bài. Mỗi bản phối lưu bước, tay, tốc độ, âm lượng đệm và chế độ lặp trên máy.
- **Tự do** chuyển sang đàn không có bài mẫu. Dùng các nút đổi quãng để di chuyển bàn phím.

Bản Android hiện chưa có chọn đoạn A–B, thu âm, nhập MIDI hoặc ảnh/PDF và xuất video. Chưa kiểm tra trên GX61 kết nối trực tiếp với thiết bị Android.

## Build trên Mac

Cần Xcode, JDK của Android Studio, Android SDK Platform 36, Build Tools 36.0.0 và NDK 27.2.12479018. Có thể đặt JAVA_HOME, ANDROID_HOME và ANDROID_NDK_HOME nếu dùng đường dẫn riêng. Từ thư mục gốc chạy

```sh
bash Android/build.sh
```

APK và SHA-256 nằm trong `dist/`. Mã Swift xuất dữ liệu bài học và 90 mẫu âm thanh stereo từ thư viện hiện có. Trình build kiểm tra bộ trộn ở 44,1 và 48 kHz rồi tạo APK bằng công cụ SDK. Dùng `--reuse-assets` để bỏ qua bước xuất lại khi chỉ sửa mã Android. Giữ nguyên khóa debug khi cài đè để giữ tiến độ.

Nguồn âm thanh và bản nhạc có trong [Mobile/Piano/Credits.txt](../Mobile/Piano/Credits.txt) và [Songbook/README.md](../Songbook/README.md). Chạm tên Mây Piano trong ứng dụng để xem ghi công.


## Kiểm thử phần dùng chung

Chạy `ANDROID_SERIAL=emulator-5592 bash Tests/AndroidCore/check.sh` với số hiệu máy ảo đang chạy. Bài kiểm thử nạp thư viện JNI trong APK, đối chiếu nhóm nốt, tay và ngón với kết quả xuất từ Swift cho cả 168 bài, sau đó thử MIDI, nối ngón, thay đổi nhịp, âm lượng, chấm điểm và chơi lại. Chỉ dùng với máy ảo.
